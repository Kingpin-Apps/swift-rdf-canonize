import Testing
@testable import RDFCanonize

/// RDF terms are sequences of Unicode code points. Two spellings that
/// Swift's `String` treats as equal (precomposed `é` and `e` followed by
/// U+0301) are different terms and sort by code point.
@Suite("Unicode code-point identity and order")
struct UnicodeScalarIdentityTests {
    static let precomposed = "\u{E9}"
    static let decomposed = "e\u{301}"

    private func expectBytes(_ actual: String, _ expected: String) {
        #expect(Array(actual.utf8) == Array(expected.utf8), "got:\n\(actual)")
    }

    @Test("Literals that differ only in normalization both survive")
    func literalsStayDistinct() throws {
        let out = try RDFCanonize.canonicalize(nquads: """
        <urn:s> <urn:p> "\(Self.precomposed)" .
        <urn:s> <urn:p> "\(Self.decomposed)" .
        """)
        expectBytes(out, "<urn:s> <urn:p> \"\(Self.decomposed)\" .\n<urn:s> <urn:p> \"\(Self.precomposed)\" .\n")
    }

    @Test("IRIs, datatypes and graph names that differ only in normalization stay distinct")
    func otherPositionsStayDistinct() throws {
        for template in ["<urn:%> <urn:p> \"x\" .", "<urn:s> <urn:%> \"x\" .", "<urn:s> <urn:p> <urn:%> .",
                         "<urn:s> <urn:p> \"x\"^^<urn:%> .", "<urn:s> <urn:p> \"x\" <urn:%> ."] {
            let parts = template.split(separator: "%")
            let input = [Self.precomposed, Self.decomposed].map { "\(parts[0])\($0)\(parts[1])\n" }.joined()
            let out = try RDFCanonize.canonicalize(nquads: input)
            #expect(out.utf8.count { $0 == 0x0A } == 2, "\(template)")
        }
    }

    @Test("Blank-node labels that differ only in normalization are two nodes")
    func blankNodesStayDistinct() throws {
        let quads: [RDFCanonize.Quad] = [
            .init(subject: .blankNode("_:\(Self.precomposed)"), predicate: .iri("urn:p"), object: .literal(.init(value: "1"))),
            .init(subject: .blankNode("_:\(Self.decomposed)"), predicate: .iri("urn:p"), object: .literal(.init(value: "2"))),
        ]
        let out = try RDFCanonize.canonicalize(quads: quads)
        #expect(out.contains("_:c14n0 "))
        #expect(out.contains("_:c14n1 "))
    }

    @Test("Output lines sort by code point")
    func outputSortsByCodePoint() throws {
        let out = try RDFCanonize.canonicalize(nquads: """
        <urn:s> <urn:p> "f" .
        <urn:s> <urn:p> "\(Self.decomposed)" .
        <urn:s> <urn:p> "\u{1F600}" .
        <urn:s> <urn:p> "\u{FF21}" .
        """)
        let values = ["\(Self.decomposed)", "f", "\u{FF21}", "\u{1F600}"]
        expectBytes(out, values.map { "<urn:s> <urn:p> \"\($0)\" .\n" }.joined())
    }

    @Test("Quads inside the first-degree hash sort by code point")
    func firstDegreeHashSortsByCodePoint() throws {
        // SHA-256 over the sorted lines of each node decides the labels,
        // so a wrong order inside the hash input swaps c14n0 and c14n1.
        // Expected value computed with an independent implementation.
        var swapped = 0
        for i in 0..<16 {
            let out = try RDFCanonize.canonicalize(nquads: """
            _:a <urn:p> "\(Self.decomposed)" .
            _:a <urn:p> "f" .
            _:b <urn:p> "\(i)" .
            """)
            let first = "_:a <urn:p> \"\(Self.decomposed)\" .\n_:a <urn:p> \"f\" .\n"
            let second = "_:a <urn:p> \"\(i)\" .\n"
            let sha = RDFCanonize.HashAlgorithm.sha256
            let aIsFirst = sha.hex(first) < sha.hex(second)
            #expect(out.contains("_:c14n\(aIsFirst ? 0 : 1) <urn:p> \"f\""), "\(i)")
            swapped += aIsFirst ? 0 : 1
        }
        #expect((1..<16).contains(swapped))
    }

    @Test("Term, literal and quad equality compare code points")
    func modelEquality() {
        typealias Term = RDFCanonize.Term
        typealias Literal = RDFCanonize.Literal
        let (a, b) = (Self.precomposed, Self.decomposed)
        #expect(Term.iri(a) != Term.iri(b))
        #expect(Term.blankNode(a) != Term.blankNode(b))
        #expect(Literal(value: a) != Literal(value: b))
        #expect(Literal(value: "x", datatype: a) != Literal(value: "x", datatype: b))
        #expect(Literal(value: "x", language: "en") != Literal(value: "x"))
        #expect(Term.iri("x") != Term.blankNode("x"))
        #expect(Set([Term.iri(a), .iri(b), .iri(a)]).count == 2)
        #expect(Literal(value: a, language: "fr") == Literal(value: a, language: "fr"))
    }
}
