import Testing
import Foundation
@testable import RDFCanonize

/// Edge-case coverage for the N-Quads parser. Exercises the escape
/// machinery in `NQuadsParser.unescape` / `unescapeIRI` (the public
/// surface only round-trips through the W3C suite) plus the malformed
/// inputs that must throw `ParseError` rather than crash.
@Suite("N-Quads parser edge cases")
struct NQuadsParserTests {

    // MARK: - Literal escapes

    @Test("\\uXXXX escape decodes to the BMP scalar")
    func unicode4HexEscape_inLiteral() throws {
        let line = #"<urn:s> <urn:p> "café" ."#
        let quads = try RDFCanonize.NQuadsParser.parse(line)
        try #require(quads.count == 1)
        guard case .literal(let lit) = quads[0].object else {
            Issue.record("object was not a literal: \(quads[0].object)")
            return
        }
        #expect(lit.value == "café")
    }

    @Test("\\UXXXXXXXX escape decodes to a supplementary-plane scalar")
    func unicode8HexEscape_inLiteral() throws {
        // \U0001F600 → 😀
        let line = #"<urn:s> <urn:p> "\U0001F600" ."#
        let quads = try RDFCanonize.NQuadsParser.parse(line)
        try #require(quads.count == 1)
        guard case .literal(let lit) = quads[0].object else {
            Issue.record("object was not a literal")
            return
        }
        #expect(lit.value == "😀")
    }

    @Test("Short escapes \\b \\t \\n \\f \\r \\\" \\' \\\\ all decode")
    func allShortEscapes_inLiteral() throws {
        // We build a literal with every short escape per the spec.
        let line = #"<urn:s> <urn:p> "\b\t\n\f\r\"\'\\" ."#
        let quads = try RDFCanonize.NQuadsParser.parse(line)
        try #require(quads.count == 1)
        guard case .literal(let lit) = quads[0].object else {
            Issue.record("object was not a literal")
            return
        }
        let expected = "\u{0008}\t\n\u{000C}\r\"'\\"
        #expect(lit.value == expected)
    }

    @Test("Malformed escapes in a literal throw", arguments: [
        #"\q"#, #"\x"#, #"\u12"#, #"\u12G4"#, #"\U0001F60"#, #"\uD800"#, #"\uDC00"#, #"\U00110000"#, #"\u+123"#,
    ])
    func malformedEscape_inLiteral(_ escape: String) {
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse("<urn:s> <urn:p> \"a\(escape)z\" .")
        }
    }

    @Test("Combining marks never merge with the syntax around them", arguments: [
        ("\"\u{301}b\"", "\u{301}b"),
        ("\"a\\n\u{301}b\"", "a\n\u{301}b"),
        ("\"an\u{301}b\"", "an\u{301}b"),
        ("\"a\\\\\u{301}\"", "a\\\u{301}"),
        ("\"\\u0065\u{301}\"", "e\u{301}"),
    ])
    func combiningMarks_inLiteral(_ source: String, _ value: String) throws {
        let quads = try RDFCanonize.NQuadsParser.parse("<urn:s> <urn:p> \(source) .")
        guard case .literal(let lit) = try #require(quads.first).object else {
            Issue.record("object was not a literal")
            return
        }
        #expect(Array(lit.value.unicodeScalars) == Array(value.unicodeScalars))
    }

    // MARK: - IRI escapes

    @Test("\\uXXXX inside an IRI decodes")
    func unicodeEscape_inIRI() throws {
        let line = #"<http://example.org/café> <urn:p> "v" ."#
        let quads = try RDFCanonize.NQuadsParser.parse(line)
        try #require(quads.count == 1)
        guard case .iri(let s) = quads[0].subject else {
            Issue.record("subject was not an IRI")
            return
        }
        #expect(s == "http://example.org/café")
    }

    @Test("Malformed IRIs throw", arguments: [
        #"<http://example.org/path\n>"#, #"<http://example.org/\u00ZZ>"#, #"<http://example.org/\uD800>"#,
        "<http://example.org/a b>", "<http://example.org/<>", "<http://example.org/{a}>",
        "<relative>", "<>", "<//host/path>", "<#fragment>", "<1a:b>",
    ])
    func malformed_IRI(_ iri: String) {
        for line in ["\(iri) <urn:p> \"v\" .", "<urn:s> \(iri) \"v\" .", "<urn:s> <urn:p> \(iri) .",
                     "<urn:s> <urn:p> \"v\"^^\(iri) .", "<urn:s> <urn:p> \"v\" \(iri) ."] {
            #expect(throws: RDFCanonize.NQuadsParser.ParseError.self, "\(line)") {
                _ = try RDFCanonize.NQuadsParser.parse(line)
            }
        }
    }

    // MARK: - Datatype + language tag

    @Test("Datatype IRI is decoded for typed literals")
    func typedLiteral_datatypeDecoded() throws {
        let line = #"<urn:s> <urn:p> "42"^^<http://www.w3.org/2001/XMLSchema#integer> ."#
        let quads = try RDFCanonize.NQuadsParser.parse(line)
        try #require(quads.count == 1)
        guard case .literal(let lit) = quads[0].object else {
            Issue.record("object was not a literal")
            return
        }
        #expect(lit.value == "42")
        #expect(lit.datatype == "http://www.w3.org/2001/XMLSchema#integer")
    }

    @Test("Language tag stripped from the lexical form")
    func languageTaggedLiteral() throws {
        let line = #"<urn:s> <urn:p> "hello"@en ."#
        let quads = try RDFCanonize.NQuadsParser.parse(line)
        try #require(quads.count == 1)
        guard case .literal(let lit) = quads[0].object else {
            Issue.record("object was not a literal")
            return
        }
        #expect(lit.value == "hello")
        #expect(lit.language == "en")
        #expect(lit.datatype == RDFCanonize.Literal.rdfLangString)
    }

    // MARK: - Multi-line input

    @Test("Comments and blank lines are skipped")
    func commentAndBlankLines() throws {
        let input = """
        # leading comment

        <urn:s> <urn:p> "v" .
        # mid comment
        <urn:s> <urn:p2> "v2" .

        """
        let quads = try RDFCanonize.NQuadsParser.parse(input)
        #expect(quads.count == 2)
    }

    @Test("CRLF line endings parse the same as LF")
    func crlfLineEndings() throws {
        let input = "<urn:s> <urn:p> \"v\" .\r\n<urn:s> <urn:p2> \"v2\" .\r\n"
        let quads = try RDFCanonize.NQuadsParser.parse(input)
        #expect(quads.count == 2)
    }

    // MARK: - Malformed input

    @Test("Unterminated IRI throws ParseError.malformedLine")
    func malformed_unterminatedIRI() {
        let line = #"<urn:s> <urn:p> <http://missing ."#
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(line)
        }
    }

    @Test("Unterminated literal throws ParseError.malformedLine")
    func malformed_unterminatedLiteral() {
        let line = #"<urn:s> <urn:p> "no closing quote ."#
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(line)
        }
    }

    @Test("Datatype with missing IRI throws ParseError.malformedLine")
    func malformed_datatypeMissingIRI() {
        let line = #"<urn:s> <urn:p> "v"^^missing ."#
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(line)
        }
    }

    @Test("Line starting with a digit throws ParseError.malformedLine")
    func malformed_bareTerm() {
        let line = "1 <urn:p> \"v\" ."
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(line)
        }
    }

    @Test("Quad with only two terms throws ParseError.malformedLine")
    func malformed_tooFewTerms() {
        let line = "<urn:s> <urn:p> ."
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(line)
        }
    }

    @Test("Quad with five terms throws ParseError.malformedLine")
    func malformed_tooManyTerms() {
        let line = #"<urn:s> <urn:p> "v" <urn:g> <urn:extra> ."#
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(line)
        }
    }

    @Test("Statements outside the grammar throw", arguments: [
        "<urn:s> <urn:p> <urn:o>",
        "<urn:s> <urn:p> <urn:o> . .",
        "<urn:s> <urn:p> <urn:o> . <urn:s> <urn:p> <urn:o> .",
        "\"a\" <urn:p> <urn:o> .",
        "<urn:s> _:p <urn:o> .",
        "<urn:s> \"p\" <urn:o> .",
        "<urn:s> <urn:p> <urn:o> \"g\" .",
        "<urn:s> <urn:p> \"x\"@ .",
        "<urn:s> <urn:p> \"x\"@en- .",
        "<urn:s> <urn:p> \"x\"@1 .",
        "<urn:s> <urn:p> \"x\"@en^^<urn:t> .",
        "<urn:s> <urn:p> \"x\"^<urn:t> .",
        "<urn:s> <urn:p> \"line\nbreak\" .",
        "<urn:s> <urn:p> _: .",
        "<urn:s> <urn:p> _:-a .",
        "<urn:s> <urn:p> _:a! .",
        "<urn:s>\u{A0}<urn:p> <urn:o> .",
        "<urn:s> <urn:p> <urn:o> .\nnot a statement",
    ])
    func malformed_statement(_ input: String) {
        #expect(throws: RDFCanonize.NQuadsParser.ParseError.self) {
            _ = try RDFCanonize.NQuadsParser.parse(input)
        }
    }

    @Test("Optional whitespace, tabs and trailing comments are accepted", arguments: [
        "<urn:s><urn:p>_:b.",
        "\t<urn:s>\t<urn:p>\t_:b\t.\t",
        "<urn:s> <urn:p> _:b . # comment",
        "<urn:s> <urn:p> _:b .# comment\r\r\n\n",
    ])
    func layoutVariants(_ input: String) throws {
        #expect(try RDFCanonize.NQuadsParser.parse(input) == [
            .init(subject: .iri("urn:s"), predicate: .iri("urn:p"), object: .blankNode("_:b")),
        ])
    }

    @Test("Blank-node labels follow the grammar", arguments: ["_:a.b", "_:0", "_:a-b", "_:a\u{B7}", "_:\u{E9}", "_:e\u{301}"])
    func blankNodeLabels(_ label: String) throws {
        #expect(try RDFCanonize.NQuadsParser.parse("\(label) <urn:p> \(label)<urn:g>.") == [
            .init(subject: .blankNode(label), predicate: .iri("urn:p"), object: .blankNode(label), graph: .iri("urn:g")),
        ])
    }
}
