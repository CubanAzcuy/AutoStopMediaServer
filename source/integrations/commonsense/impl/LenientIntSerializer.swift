import CoreBasics

/// A number the actor may send loosely: 4, 4.5 (rounded) or "4". Anything else ("N/A", an object)
/// is no number.
struct LenientInt: Decodable {
    var value: Int?

    init(from decoder: Decoder) throws {
        let primitive = try decoder.singleValueContainer()
        let number =
            (try? primitive.decode(Double.self))
            ?? (try? primitive.decode(String.self))
            .flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        value = number.flatMap { $0.isFinite ? Int(exactly: $0.rounded()) : nil }
    }
}
