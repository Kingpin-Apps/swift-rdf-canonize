extension RDFCanonize {
    /// Strict parser for the [RDF 1.1 N-Quads grammar](https://www.w3.org/TR/n-quads/#sec-grammar).
    ///
    /// Works on Unicode scalars, because a combining mark or CRLF would
    /// otherwise merge with the syntax character before it. Anything
    /// outside the grammar throws `ParseError`; nothing is skipped.
    enum NQuadsParser {
        enum ParseError: Error, CustomStringConvertible {
            case malformedLine(String)
            var description: String {
                switch self {
                case .malformedLine(let s): return "malformed N-Quads line: \(s)"
                }
            }
        }

        static func parse(_ input: String) throws -> [Quad] {
            var scanner = Scanner(input)
            var quads: [Quad] = []
            while let quad = try scanner.nextStatement() { quads.append(quad) }
            return quads
        }

        /// `LANGTAG` without the leading `@`: `[a-zA-Z]+ ('-' [a-zA-Z0-9]+)*`.
        static func isLanguageTag(_ tag: String) -> Bool {
            let subtags = tag.utf8.split(separator: UInt8(ascii: "-"), omittingEmptySubsequences: false)
            return subtags.enumerated().allSatisfy { index, subtag in
                !subtag.isEmpty && subtag.allSatisfy { byte in
                    let scalar = Unicode.Scalar(byte)
                    return isASCIILetter(scalar) || (index > 0 && isDigit(scalar))
                }
            }
        }

        // MARK: Character classes

        private static func isASCIILetter(_ s: Unicode.Scalar) -> Bool {
            ("a"..."z").contains(s) || ("A"..."Z").contains(s)
        }

        private static func isDigit(_ s: Unicode.Scalar) -> Bool { ("0"..."9").contains(s) }

        private static func isEOL(_ s: Unicode.Scalar) -> Bool { s == "\n" || s == "\r" }

        /// `PN_CHARS_U`, which in N-Quads includes `_` and `:`.
        private static func isLabelStart(_ s: Unicode.Scalar) -> Bool {
            if isASCIILetter(s) || s == "_" || s == ":" { return true }
            switch s.value {
            case 0xC0...0xD6, 0xD8...0xF6, 0xF8...0x2FF, 0x370...0x37D, 0x37F...0x1FFF,
                 0x200C...0x200D, 0x2070...0x218F, 0x2C00...0x2FEF, 0x3001...0xD7FF,
                 0xF900...0xFDCF, 0xFDF0...0xFFFD, 0x10000...0xEFFFF:
                return true
            default:
                return false
            }
        }

        /// `PN_CHARS`.
        private static func isLabelPart(_ s: Unicode.Scalar) -> Bool {
            if isLabelStart(s) || isDigit(s) || s == "-" { return true }
            switch s.value {
            case 0xB7, 0x300...0x36F, 0x203F...0x2040: return true
            default: return false
            }
        }

        // MARK: Scanner

        private struct Scanner {
            private let scalars: [Unicode.Scalar]
            private var index = 0
            /// Start of the current line, for error messages.
            private var lineStart = 0

            init(_ input: String) { scalars = Array(input.unicodeScalars) }

            private var peek: Unicode.Scalar? { index < scalars.count ? scalars[index] : nil }

            private var malformed: ParseError {
                let end = scalars[lineStart...].firstIndex(where: isEOL) ?? scalars.count
                return .malformedLine(text(lineStart..<end))
            }

            private func text(_ range: Range<Int>) -> String {
                var out = String.UnicodeScalarView()
                out.append(contentsOf: scalars[range])
                return String(out)
            }

            /// Consume `expected` or throw.
            private mutating func expect(_ expected: Unicode.Scalar) throws {
                guard peek == expected else { throw malformed }
                index += 1
            }

            private mutating func skip(while matches: (Unicode.Scalar) -> Bool) {
                while let s = peek, matches(s) { index += 1 }
            }

            /// The next statement, or nil at the end of the document.
            mutating func nextStatement() throws -> Quad? {
                while true {
                    skipSpace()
                    guard let s = peek else { return nil }
                    if isEOL(s) {
                        index += 1
                        lineStart = index
                    } else if s == "#" {
                        skip { !isEOL($0) }
                    } else {
                        return try statement()
                    }
                }
            }

            private mutating func skipSpace() { skip { $0 == " " || $0 == "\t" } }

            private mutating func statement() throws -> Quad {
                let subject = try resource()
                skipSpace()
                let predicate = Term.iri(try iri())
                skipSpace()
                let object = peek == "\"" ? Term.literal(try literal()) : try resource()
                skipSpace()
                let graph = peek == "." ? nil : try resource()
                skipSpace()
                try expect(".")
                skipSpace()
                if peek == "#" { skip { !isEOL($0) } }
                if let s = peek, !isEOL(s) { throw malformed }
                return Quad(subject: subject, predicate: predicate, object: object, graph: graph)
            }

            /// An IRI or a blank node.
            private mutating func resource() throws -> Term {
                peek == "<" ? .iri(try iri()) : .blankNode(try blankNodeLabel())
            }

            private mutating func blankNodeLabel() throws -> String {
                let start = index
                try expect("_")
                try expect(":")
                guard let first = peek, isLabelStart(first) || isDigit(first) else { throw malformed }
                skip { isLabelPart($0) || $0 == "." }
                // A label cannot end in a dot; that dot ends the statement.
                while scalars[index - 1] == "." { index -= 1 }
                return text(start..<index)
            }

            /// `IRIREF`, which must also be absolute.
            private mutating func iri() throws -> String {
                try expect("<")
                var out = String.UnicodeScalarView()
                while let s = peek, s != ">" {
                    index += 1
                    switch s {
                    case "\\":
                        out.append(try unicodeEscape())
                    case "\u{0}"..."\u{20}", "<", "\"", "{", "}", "|", "^", "`":
                        throw malformed
                    default:
                        out.append(s)
                    }
                }
                try expect(">")
                guard hasScheme(out) else { throw malformed }
                return String(out)
            }

            private func hasScheme(_ iri: String.UnicodeScalarView) -> Bool {
                guard let first = iri.first, isASCIILetter(first),
                      let colon = iri.firstIndex(of: ":") else { return false }
                return iri[..<colon].allSatisfy {
                    isASCIILetter($0) || isDigit($0) || $0 == "+" || $0 == "-" || $0 == "."
                }
            }

            private mutating func literal() throws -> Literal {
                try expect("\"")
                var value = String.UnicodeScalarView()
                while let s = peek, s != "\"" {
                    if isEOL(s) { throw malformed }
                    index += 1
                    value.append(s == "\\" ? try literalEscape() : s)
                }
                try expect("\"")

                if peek == "@" {
                    index += 1
                    let start = index
                    skip { isASCIILetter($0) || isDigit($0) || $0 == "-" }
                    let tag = text(start..<index)
                    guard isLanguageTag(tag) else { throw malformed }
                    return Literal(value: String(value), datatype: Literal.rdfLangString, language: tag)
                }
                if peek == "^" {
                    index += 1
                    try expect("^")
                    return Literal(value: String(value), datatype: try iri())
                }
                return Literal(value: String(value))
            }

            /// `ECHAR | UCHAR`, after the backslash.
            private mutating func literalEscape() throws -> Unicode.Scalar {
                let decoded: Unicode.Scalar
                switch peek {
                case "b": decoded = "\u{8}"
                case "t": decoded = "\t"
                case "n": decoded = "\n"
                case "f": decoded = "\u{C}"
                case "r": decoded = "\r"
                case "\"": decoded = "\""
                case "'": decoded = "'"
                case "\\": decoded = "\\"
                default: return try unicodeEscape()
                }
                index += 1
                return decoded
            }

            /// `UCHAR` (`uXXXX` or `UXXXXXXXX`), after the backslash.
            /// Surrogates and values above U+10FFFF throw.
            private mutating func unicodeEscape() throws -> Unicode.Scalar {
                let length: Int
                switch peek {
                case "u": length = 4
                case "U": length = 8
                default: throw malformed
                }
                index += 1
                var value: UInt32 = 0
                for _ in 0..<length {
                    guard let s = peek, s.properties.isASCIIHexDigit,
                          let digit = Character(s).hexDigitValue else { throw malformed }
                    value = value << 4 | UInt32(digit)
                    index += 1
                }
                guard let scalar = Unicode.Scalar(value) else { throw malformed }
                return scalar
            }
        }
    }
}
