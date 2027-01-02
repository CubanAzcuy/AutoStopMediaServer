import DataAccountApi

/// PINs as salted PBKDF2 hashes, so the database never holds one as typed. (Four digits are few: this keeps them out of sight, it can't make
/// them strong.)
enum PinHasher {
    private static let iterations = 20_000
    private static let keyBytes = 32
    private static let saltBytes = 16

    /// A PIN is exactly 4 digits.
    static func requireValid(_ pin: String) throws {
        guard pin.utf8.count == 4,
            pin.utf8.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) })
        else {
            throw SubAccountError.invalidPin
        }
    }

    static func newSalt() -> String {
        var generator = SystemRandomNumberGenerator()
        return toHex(
            (0..<saltBytes).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        )
    }

    static func hash(_ pin: String, salt: String) -> String {
        toHex(
            pbkdf2HmacSHA256(
                password: Array(pin.utf8),
                salt: hexToBytes(salt),
                iterations: iterations,
                keyLength: keyBytes,
            )
        )
    }

    /// Compares in constant time.
    static func matches(_ pin: String, salt: String, expectedHash: String) -> Bool {
        let actual = hexToBytes(hash(pin, salt: salt))
        let expected = hexToBytes(expectedHash)
        guard actual.count == expected.count else { return false }
        var difference: UInt8 = 0
        for place in actual.indices { difference |= actual[place] ^ expected[place] }
        return difference == 0
    }

    private static func toHex(_ bytes: [UInt8]) -> String {
        let digits = Array("0123456789abcdef".utf8)
        return String(
            decoding: bytes.flatMap { byte in [digits[Int(byte >> 4)], digits[Int(byte & 15)]] },
            as: UTF8.self,
        )
    }

    /// Empty for text that isn't hex.
    private static func hexToBytes(_ hex: String) -> [UInt8] {
        let text = Array(hex.utf8)
        let bytes = stride(from: 0, to: text.count - 1, by: 2)
            .compactMap { place in
                UInt8(String(decoding: text[place...place + 1], as: UTF8.self), radix: 16)
            }
        return bytes.count * 2 == text.count ? bytes : []
    }
}
