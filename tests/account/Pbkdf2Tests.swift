import XCTest

@testable import DataAccountImpl

final class Pbkdf2Tests: XCTestCase {
    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    /// FIPS 180-4's examples.
    func testSha256() {
        XCTAssertEqual(
            hex(sha256([])),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
        )
        XCTAssertEqual(
            hex(sha256(Array("abc".utf8))),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
        )
        XCTAssertEqual(
            hex(sha256(Array("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8))),
            "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
        )
    }

    /// RFC 4231, cases 2 and 6 (a key longer than a block).
    func testHmac() {
        XCTAssertEqual(
            hex(
                HmacSHA256(key: Array("Jefe".utf8)).code(Array("what do ya want for nothing?".utf8))
            ),
            "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
        )
        let long = [UInt8](repeating: 0xaa, count: 131)
        XCTAssertEqual(
            hex(
                HmacSHA256(key: long)
                    .code(Array("Test Using Larger Than Block-Size Key - Hash Key First".utf8))
            ),
            "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
        )
    }

    /// RFC 7914, section 11.
    func testPbkdf2() {
        let one = pbkdf2HmacSHA256(
            password: Array("passwd".utf8),
            salt: Array("salt".utf8),
            iterations: 1,
            keyLength: 64,
        )
        XCTAssertEqual(
            hex(one),
            "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc"
                + "49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783",
        )
        let many = pbkdf2HmacSHA256(
            password: Array("Password".utf8),
            salt: Array("NaCl".utf8),
            iterations: 80_000,
            keyLength: 64,
        )
        XCTAssertEqual(
            hex(many),
            "4ddcd8f60b98be21830cee5ef22701f9641a4418d04c0414aeff08876b34ab56"
                + "a1d425a1225833549adb841b51c9b3176a272bdebba1d078478f62b397f33c8d",
        )
    }
}
