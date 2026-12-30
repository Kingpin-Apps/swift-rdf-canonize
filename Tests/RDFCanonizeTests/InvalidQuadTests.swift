import Testing
@testable import RDFCanonize

/// Quads built by the caller are checked where N-Quads has no way to
/// escape or express the value.
@Suite("Caller-built quads that N-Quads cannot express")
struct InvalidQuadTests {
    private func quad(_ object: RDFCanonize.Term) -> RDFCanonize.Quad {
        .init(subject: .iri("urn:s"), predicate: .iri("urn:p"), object: object)
    }

    @Test("A malformed language tag throws instead of reaching the output", arguments: [
        "en .\n<urn:injected> <urn:p> \"x\"@en", "", "en-", "-en", "en_US", "en US", "1en", "\u{E9}n", "e\u{301}",
    ])
    func malformedLanguageTag(_ tag: String) {
        #expect(throws: (any Error).self) {
            _ = try RDFCanonize.canonicalize(quads: [quad(.literal(.init(value: "x", language: tag)))])
        }
    }

    @Test("Well-formed language tags are written unchanged", arguments: ["en", "EN-us", "de-1996", "x-private"])
    func wellFormedLanguageTag(_ tag: String) throws {
        let out = try RDFCanonize.canonicalize(quads: [quad(.literal(.init(value: "x", language: tag)))])
        #expect(out == "<urn:s> <urn:p> \"x\"@\(tag) .\n")
    }

    @Test("Terms in positions RDF does not allow throw")
    func misplacedTerms() {
        let iri = RDFCanonize.Term.iri("urn:i"), blank = RDFCanonize.Term.blankNode("_:b")
        let literal = RDFCanonize.Term.literal(.init(value: "x"))
        let quads: [RDFCanonize.Quad] = [
            .init(subject: literal, predicate: iri, object: iri),
            .init(subject: iri, predicate: blank, object: iri),
            .init(subject: iri, predicate: literal, object: iri),
            .init(subject: iri, predicate: iri, object: iri, graph: literal),
        ]
        for q in quads {
            #expect(throws: (any Error).self) { _ = try RDFCanonize.canonicalize(quads: [q]) }
        }
    }

    @Test("Quads that are written identically collapse to one line")
    func identicalLinesCollapse() throws {
        let out = try RDFCanonize.canonicalize(quads: [
            quad(.literal(.init(value: "x", language: "en"))),
            quad(.literal(.init(value: "x", datatype: RDFCanonize.Literal.rdfLangString, language: "en"))),
        ])
        #expect(out == "<urn:s> <urn:p> \"x\"@en .\n")
    }
}
