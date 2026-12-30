import Testing
@testable import RDFCanonize

/// `workFactor` is the n-degree-hash poison-graph defense. The W3C
/// test074 covers one specific 10-node clique; these tests
/// parameterize the size + bound combination so future tweaks don't
/// silently regress the bounded-iteration safeguard.
@Suite("Poison-graph workFactor enforcement")
struct PoisonGraphTests {

    /// Build the n-node symmetric clique used by W3C test074:
    /// `_:b{i} <urn:p> _:b{j}` for every i ≠ j. The resulting graph
    /// is the canonical poison shape — every blank node has identical
    /// first-degree neighborhoods, so the algorithm has to permute
    /// all n! orderings to find the lexicographic minimum.
    private static func clique(nodes n: Int) -> [RDFCanonize.Quad] {
        var out: [RDFCanonize.Quad] = []
        out.reserveCapacity(n * (n - 1))
        for i in 0..<n {
            for j in 0..<n where i != j {
                out.append(.init(
                    subject: .blankNode("_:b\(i)"),
                    predicate: .iri("urn:p"),
                    object: .blankNode("_:b\(j)")
                ))
            }
        }
        return out
    }

    @Test(
        "Bounded-iteration safeguard rejects symmetric cliques larger than the workFactor budget",
        arguments: [
            // Small (nodes, workFactor) pairs that prove the budget
            // throws quickly. Larger combinations (e.g. 12 × wf:3) take
            // minutes of permutation search before throwing; the W3C
            // suite's `test074` covers the full 10-node clique at the
            // default unbounded workFactor.
            (nodes: 5, wf: 1),
            (nodes: 6, wf: 1),
            (nodes: 7, wf: 1),
            (nodes: 8, wf: 1),
        ]
    )
    func cliqueBound(_ args: (nodes: Int, wf: Int)) {
        let quads = Self.clique(nodes: args.nodes)
        #expect(throws: RDFCanonize.CanonicalizeError.self) {
            _ = try RDFCanonize.canonicalize(quads: quads, workFactor: args.wf)
        }
    }

    @Test("Three-node clique succeeds under a modest workFactor")
    func smallCliqueSucceeds() throws {
        let out = try RDFCanonize.canonicalize(quads: Self.clique(nodes: 3), workFactor: 3)
        // 3 nodes × 2 outgoing edges = 6 quads, three distinct canonical
        // labels. The exact serialization is asserted by the W3C suite;
        // here we only need non-empty output.
        #expect(!out.isEmpty)
    }

    @Test("Default workFactor (`.max`) canonicalizes a small clique without throwing")
    func smallCliqueDefaultBudget() throws {
        let out = try RDFCanonize.canonicalize(quads: Self.clique(nodes: 3))
        #expect(!out.isEmpty)
    }

    /// Two identical blank-node stars, each with `leaves` identical
    /// leaf blank nodes. Each star node relates to many indistinguishable
    /// leaves, so n-degree hashing walks leaves! orderings per call
    /// without recursing deeper.
    static func stars(leaves k: Int) -> [RDFCanonize.Quad] {
        var out: [RDFCanonize.Quad] = []
        for s in 0..<2 {
            for l in 0..<k {
                out.append(.init(subject: .blankNode("_:s\(s)"), predicate: .iri("urn:p"),
                                 object: .blankNode("_:s\(s)l\(l)")))
                out.append(.init(subject: .blankNode("_:s\(s)l\(l)"), predicate: .iri("urn:q"),
                                 object: .literal(.init(value: "x"))))
            }
        }
        return out
    }

    /// `nodes` blank nodes, each linked to one leaf in `graphs` named graphs.
    private static func sharedLeaf(nodes: Int, graphs: Int) -> [RDFCanonize.Quad] {
        (0..<nodes).flatMap { n in
            (0..<graphs).map { g in
                .init(subject: .blankNode("_:n\(n)"), predicate: .iri("urn:p"),
                      object: .blankNode("_:leaf"), graph: .iri("urn:g\(g)"))
            }
        }
    }

    /// One directed ring of identical blank nodes.
    private static func cycle(nodes: Int) -> [RDFCanonize.Quad] {
        (0..<nodes).map { n in
            .init(subject: .blankNode("_:r\(n)"), predicate: .iri("urn:p"),
                  object: .blankNode("_:r\((n + 1) % nodes)"))
        }
    }

    /// Two identical directed chains whose nodes differ along the chain,
    /// so resolving the first pair walks a whole chain in nested calls.
    private static func twinChains(nodes: Int) -> [RDFCanonize.Quad] {
        (0..<2).flatMap { c in
            (0..<nodes).flatMap { n -> [RDFCanonize.Quad] in
                let node = RDFCanonize.Term.blankNode("_:c\(c)n\(n)")
                return [
                    .init(subject: node, predicate: .iri("urn:i"), object: .literal(.init(value: "\(n)"))),
                    .init(subject: node, predicate: .iri("urn:p"), object: .blankNode("_:c\(c)n\(n + 1)")),
                ]
            }
        }
    }

    @Test("A finite workFactor bounds permutations of identical neighbours, not just recursion")
    func starBound() {
        let start = ContinuousClock.now
        #expect(throws: RDFCanonize.CanonicalizeError.self) {
            _ = try RDFCanonize.canonicalize(quads: Self.stars(leaves: 10), workFactor: 2)
        }
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test("A finite workFactor also stops large stars and long permutations early", arguments: [
        PoisonGraphTests.stars(leaves: 160),
        PoisonGraphTests.stars(leaves: 1000),
        PoisonGraphTests.sharedLeaf(nodes: 8, graphs: 200),
        PoisonGraphTests.cycle(nodes: 400),
    ])
    func largeInputsFailFast(_ quads: [RDFCanonize.Quad]) {
        let start = ContinuousClock.now
        #expect(throws: RDFCanonize.CanonicalizeError.self) {
            _ = try RDFCanonize.canonicalize(quads: quads, workFactor: 3)
        }
        #expect(ContinuousClock.now - start < .seconds(20))
    }

    @Test("Symmetric graphs of realistic size stay within a finite workFactor")
    func moderateSymmetryFits() throws {
        for quads in [Self.cycle(nodes: 60), Self.twinChains(nodes: 500)] {
            let bounded = try RDFCanonize.canonicalize(quads: quads, workFactor: 2)
            #expect(try bounded == RDFCanonize.canonicalize(quads: quads))
        }
    }

    @Test("Long symmetric chains do not exhaust the stack")
    func deepChain() async throws {
        // Runs on a cooperative-pool thread, whose stack is small.
        let out = try await Task.detached {
            try RDFCanonize.canonicalize(quads: Self.twinChains(nodes: 1500))
        }.value
        #expect(out.utf8.count { $0 == 0x0A } == 4 * 1500)
    }

    @Test("Lazy permutations enumerate every ordering exactly once")
    func lazyPermutations() {
        let perms = Array(RDFCanonize.Canonicalizer.permutations(of: [1, 2, 3, 4]))
        #expect(perms.count == 24)
        #expect(Set(perms.map { $0.map(String.init).joined() }).count == 24)
        #expect(Array(RDFCanonize.Canonicalizer.permutations(of: [Int]())) == [[]])
        #expect(Array(RDFCanonize.Canonicalizer.permutations(of: [7])) == [[7]])
    }
}
