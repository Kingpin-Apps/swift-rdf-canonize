extension RDFCanonize {
    /// A string compared, ordered and hashed by its UTF-8 bytes, which is
    /// the same as Unicode code point order.
    ///
    /// Swift's `String` treats canonically equivalent text (`é` and `e` +
    /// U+0301) as equal and sorts it by normalized form. RDF terms are
    /// plain code-point sequences, so every set, map, sort and equality
    /// check over terms, blank-node labels or quads goes through this type.
    struct ScalarString: Sendable, Hashable, Comparable, ExpressibleByStringLiteral {
        let value: String

        init(_ value: String) {
            var value = value
            value.makeContiguousUTF8()
            self.value = value
        }

        init(stringLiteral value: String) { self.init(value) }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.value.utf8.elementsEqual(rhs.value.utf8)
        }

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.value.utf8.lexicographicallyPrecedes(rhs.value.utf8)
        }

        func hash(into hasher: inout Hasher) {
            var value = value
            value.withUTF8 { bytes in
                hasher.combine(bytes.count)
                hasher.combine(bytes: UnsafeRawBufferPointer(bytes))
            }
        }
    }
}
