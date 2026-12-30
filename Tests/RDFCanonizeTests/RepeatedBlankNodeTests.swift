import Testing
@testable import RDFCanonize

/// A quad that mentions one blank node in several positions counts once
/// for that node. Expected values come from an independent RDFC-1.0
/// implementation written from the specification text.
@Suite("Blank node repeated within one quad")
struct RepeatedBlankNodeTests {
    @Test("Self-loop is hashed once")
    func selfLoop() throws {
        #expect(try RDFCanonize.canonicalize(nquads: """
        _:e1 <urn:p1> _:e1 .
        _:e1 <urn:p0> _:e0 .
        """) == "_:c14n0 <urn:p0> _:c14n1 .\n_:c14n0 <urn:p1> _:c14n0 .\n")
    }

    @Test("Each repeated position feeds the first-degree hash once", arguments: [
        ("_:x <urn:p> _:x .", "_:a <urn:p> _:a .\n"),
        ("_:x <urn:p> \"v\" _:x .", "_:a <urn:p> \"v\" _:a .\n"),
        ("<urn:s> <urn:p> _:x _:x .", "<urn:s> <urn:p> _:a _:a .\n"),
        ("_:x <urn:p> _:x _:x .", "_:a <urn:p> _:a _:a .\n"),
    ])
    func repeatedPositions(_ quad: String, _ hashInput: String) throws {
        let sha = RDFCanonize.HashAlgorithm.sha256
        var orders = Set<Bool>()
        for i in 0..<16 {
            let out = try RDFCanonize.canonicalize(nquads: "\(quad)\n_:other <urn:q> \"\(i)\" .\n")
            let otherIsFirst = sha.hex("_:a <urn:q> \"\(i)\" .\n") < sha.hex(hashInput)
            #expect(out.contains("_:c14n\(otherIsFirst ? 0 : 1) <urn:q>"), "\(i)")
            orders.insert(otherIsFirst)
        }
        #expect(orders.count == 2)
    }
}
