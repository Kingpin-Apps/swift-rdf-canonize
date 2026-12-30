import Foundation
import Crypto

extension RDFCanonize {
    /// Hash algorithm selector for [RDFC-1.0](https://www.w3.org/TR/rdf-canon/).
    ///
    /// The spec is normative on SHA-256 as the default; SHA-384 is
    /// supported as an alternative and exercised by W3C test #test075.
    public enum HashAlgorithm: String, Sendable, Hashable {
        case sha256
        case sha384

        /// Hex-encoded digest of the UTF-8 bytes of `s`.
        func hex(_ s: String) -> String {
            let data = Data(s.utf8)
            switch self {
            case .sha256:
                return Self.hex(SHA256.hash(data: data))
            case .sha384:
                return Self.hex(SHA384.hash(data: data))
            }
        }

        private static func hex(_ digest: some Sequence<UInt8>) -> String {
            let digits = Array("0123456789abcdef".utf8)
            var out: [UInt8] = []
            for byte in digest {
                out.append(digits[Int(byte >> 4)])
                out.append(digits[Int(byte & 0x0F)])
            }
            return String(decoding: out, as: UTF8.self)
        }
    }
}
