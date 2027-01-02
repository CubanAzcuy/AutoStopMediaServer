import CoreBasics

/// The actor's content_domains: an object of 0–5 levels, though it sends it as a string holding that JSON ("{\"violence\":3,…}"). Takes either;
/// levels that aren't numbers are left out.
struct ContentDomains: Decodable {
    var levels: [String: Int]

    init(from decoder: Decoder) throws {
        if let words = try? decoder.singleValueContainer().decode(String.self) {
            levels =
                (try? JSONDecoder().decode(ContentDomains.self, from: Data(words.utf8)))?.levels
                ?? [:]
        } else if let object = try? decoder.singleValueContainer().decode([String: Level].self) {
            levels = object.compactMapValues(\.value)
        } else {
            levels = [:]
        }
    }

    /// One area's level: a whole number, also as a string.
    private struct Level: Decodable {
        var value: Int?

        init(from decoder: Decoder) throws {
            let primitive = try decoder.singleValueContainer()
            value =
                (try? primitive.decode(Int.self))
                ?? (try? primitive.decode(String.self)).flatMap { Int($0) }
        }
    }
}
