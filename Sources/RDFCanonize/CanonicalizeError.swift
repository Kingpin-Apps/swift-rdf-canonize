import Foundation

extension RDFCanonize {
    /// Errors raised by the canonicalization algorithm.
    public enum CanonicalizeError: Error, CustomStringConvertible, Sendable {
        /// N-Degree Hash Quads used up one of the allowances that a finite
        /// `workFactor` sets: nested calls, orderings of related nodes, or
        /// the fixed ceiling on total work. `limit` is the one reached.
        ///
        /// Inputs that hit this bound are "poison graphs" — symmetric
        /// blank-node topologies where the search space grows faster
        /// than the work factor permits. Raise `workFactor` to allow
        /// more iterations (only `.max` lifts the fixed ceiling), or surface this as a rejection per the
        /// W3C [poison-graph test guidance](https://www.w3.org/TR/rdf-canon/#dfn-poison-dataset).
        case iterationLimitExceeded(limit: Int)

        public var description: String {
            switch self {
            case .iterationLimitExceeded(let n):
                return "RDFC-1.0 N-Degree Hash exceeded its work limit (\(n))."
            }
        }
    }
}
