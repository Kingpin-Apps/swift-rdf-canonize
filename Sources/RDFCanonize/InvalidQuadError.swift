extension RDFCanonize {
    /// Raised when a quad passed to `canonicalize(quads:)` cannot be
    /// written as N-Quads.
    public enum InvalidQuadError: Error, CustomStringConvertible, Sendable {
        /// A literal's language tag does not match the N-Quads `LANGTAG`
        /// rule. N-Quads has no escape syntax for language tags.
        case malformedLanguageTag(String)

        /// A term is in a position RDF does not allow, such as a literal
        /// subject or a blank-node predicate.
        case misplacedTerm(Term)

        public var description: String {
            switch self {
            case .malformedLanguageTag(let tag):
                return "malformed language tag: \(tag.debugDescription)"
            case .misplacedTerm(let term):
                return "term not allowed in this position of a quad: \(term)"
            }
        }
    }
}
