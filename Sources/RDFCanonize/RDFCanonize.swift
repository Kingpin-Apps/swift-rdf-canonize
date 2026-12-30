import Foundation

/// Swift implementation of [RDF Dataset Canonicalization](https://www.w3.org/TR/rdf-canon/)
/// (RDFC-1.0, also known as URDNA2015).
///
/// `RDFCanonize` is the public namespace for the package. Public entry
/// points are static functions; there is no instance to construct.
///
/// See the catalog documentation for an overview, quickstart, and the
/// current conformance picture against the
/// [w3c/rdf-canon](https://github.com/w3c/rdf-canon) test suite.
public enum RDFCanonize {}

extension RDFCanonize {
    /// Canonicalize an N-Quads document. Returns canonical N-Quads
    /// with `_:c14n0`, `_:c14n1`, … blank-node labels in Unicode code
    /// point order.
    ///
    /// The input must be well-formed N-Quads with absolute IRIs;
    /// anything else throws.
    public static func canonicalize(
        nquads: String,
        hashAlgorithm: HashAlgorithm = .sha256,
        workFactor: Int = .max
    ) throws -> String {
        let quads = try NQuadsParser.parse(nquads)
        return try canonicalize(
            quads: quads,
            hashAlgorithm: hashAlgorithm,
            workFactor: workFactor
        )
    }

    /// Canonicalize an already-parsed list of quads.
    ///
    /// Throws `InvalidQuadError` for a quad that N-Quads cannot express.
    public static func canonicalize(
        quads: [Quad],
        hashAlgorithm: HashAlgorithm = .sha256,
        workFactor: Int = .max
    ) throws -> String {
        // An RDF dataset is a set — duplicate quads collapse to one.
        // RDFC-1.0 operates on the deduplicated dataset.
        let dataset = try deduplicate(quads.map(validated))
        let labels = try Canonicalizer.canonicalLabels(
            for: dataset,
            hashAlgorithm: hashAlgorithm,
            workFactor: workFactor
        )
        let lines = dataset.map { ScalarString(NQuadsWriter.serialize(quad: relabel($0, with: labels))) }
        return NQuadsWriter.serialize(lines: lines.sorted().map(\.value))
    }

    /// Reject what N-Quads cannot express, and reduce literals to what it
    /// does express so that quads written identically compare equal.
    private static func validated(_ quad: Quad) throws -> Quad {
        if case .literal = quad.subject { throw InvalidQuadError.misplacedTerm(quad.subject) }
        guard case .iri = quad.predicate else { throw InvalidQuadError.misplacedTerm(quad.predicate) }
        if let graph = quad.graph, case .literal = graph { throw InvalidQuadError.misplacedTerm(graph) }

        guard case .literal(let literal) = quad.object else { return quad }
        if let tag = literal.language, !NQuadsParser.isLanguageTag(tag) {
            throw InvalidQuadError.malformedLanguageTag(tag)
        }
        var quad = quad
        quad.object = .literal(Literal(
            value: literal.value,
            datatype: literal.language == nil ? literal.datatype : Literal.rdfLangString,
            language: literal.language
        ))
        return quad
    }

    /// Stable dedup: keep first occurrence, preserve original order.
    private static func deduplicate(_ quads: [Quad]) -> [Quad] {
        var seen: Set<Quad> = []
        var out: [Quad] = []
        out.reserveCapacity(quads.count)
        for q in quads where seen.insert(q).inserted {
            out.append(q)
        }
        return out
    }

    private static func relabel(_ quad: Quad, with labels: [ScalarString: String]) -> Quad {
        Quad(
            subject: relabel(quad.subject, with: labels),
            predicate: quad.predicate,
            object: relabel(quad.object, with: labels),
            graph: quad.graph.map { relabel($0, with: labels) }
        )
    }

    private static func relabel(_ term: Term, with labels: [ScalarString: String]) -> Term {
        if case .blankNode(let id) = term, let canonical = labels[ScalarString(id)] {
            return .blankNode(canonical)
        }
        return term
    }
}
