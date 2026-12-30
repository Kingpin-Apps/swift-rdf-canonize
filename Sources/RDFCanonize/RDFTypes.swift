extension RDFCanonize {
    /// A single RDF quad: subject + predicate + object + optional
    /// graph name.
    ///
    /// Equality and hashing of quads, terms and literals compare Unicode
    /// code points. Strings that Swift considers equal but that use
    /// different code points (`é` and `e` + U+0301) are different terms.
    public struct Quad: Sendable, Hashable {
        public var subject: Term
        public var predicate: Term
        public var object: Term
        public var graph: Term?

        public init(subject: Term, predicate: Term, object: Term, graph: Term? = nil) {
            self.subject = subject
            self.predicate = predicate
            self.object = object
            self.graph = graph
        }
    }

    /// An RDF term: IRI, blank node, or literal.
    public enum Term: Sendable, Hashable {
        case iri(String)
        case blankNode(String)
        case literal(Literal)

        public static func == (lhs: Term, rhs: Term) -> Bool {
            switch (lhs, rhs) {
            case (.iri(let a), .iri(let b)), (.blankNode(let a), .blankNode(let b)):
                return ScalarString(a) == ScalarString(b)
            case (.literal(let a), .literal(let b)):
                return a == b
            default:
                return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .iri(let iri):
                hasher.combine(0)
                hasher.combine(ScalarString(iri))
            case .blankNode(let id):
                hasher.combine(1)
                hasher.combine(ScalarString(id))
            case .literal(let literal):
                hasher.combine(2)
                hasher.combine(literal)
            }
        }
    }

    /// An RDF literal: lexical form, datatype, optional language /
    /// direction.
    public struct Literal: Sendable, Hashable {
        public var value: String
        public var datatype: String
        public var language: String?
        /// Base direction. RDF 1.1 N-Quads cannot express it, so it does
        /// not appear in the canonical output.
        public var direction: String?

        public static let xsdString = "http://www.w3.org/2001/XMLSchema#string"
        public static let rdfLangString = "http://www.w3.org/1999/02/22-rdf-syntax-ns#langString"

        public init(
            value: String,
            datatype: String = Literal.xsdString,
            language: String? = nil,
            direction: String? = nil
        ) {
            self.value = value
            self.datatype = datatype
            self.language = language
            self.direction = direction
        }

        public static func == (lhs: Literal, rhs: Literal) -> Bool {
            ScalarString(lhs.value) == ScalarString(rhs.value)
                && ScalarString(lhs.datatype) == ScalarString(rhs.datatype)
                && lhs.language.map { ScalarString($0) } == rhs.language.map { ScalarString($0) }
                && lhs.direction.map { ScalarString($0) } == rhs.direction.map { ScalarString($0) }
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(ScalarString(value))
            hasher.combine(ScalarString(datatype))
            hasher.combine(language.map { ScalarString($0) })
            hasher.combine(direction.map { ScalarString($0) })
        }
    }
}
