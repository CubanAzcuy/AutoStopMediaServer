// A blurhash's first colour is the picture's average: characters 2–5, base 83, as 0xRRGGBB.
// See https://github.com/woltapp/blurhash (Algorithm.md).

private let base83 = Array(
    "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~"
)

extension String {
    /// The average colour of the picture this blurhash describes (0xRRGGBB), or nil if it's
    /// malformed.
    func blurHashAverage() -> Int? {
        let characters = Array(self)
        guard characters.count >= 6 else { return nil }
        var value = 0
        for character in characters[2..<6] {
            guard let digit = base83.firstIndex(of: character) else { return nil }
            value = value * 83 + digit
        }
        return value & 0xFFFFFF
    }
}
