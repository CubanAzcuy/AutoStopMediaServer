/// Plex's booleans come as true / false, 0 / 1 or "0" / "1"; anything else reads as false.
@propertyWrapper
struct PlexBoolean: Decodable, Equatable, Sendable {
    var wrappedValue: Bool

    init(wrappedValue: Bool) {
        self.wrappedValue = wrappedValue
    }

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let boolean = try? value.decode(Bool.self) {
            wrappedValue = boolean
        } else if let number = try? value.decode(Int.self) {
            wrappedValue = number == 1
        } else if let text = try? value.decode(String.self) {
            wrappedValue = text == "1" || text.lowercased() == "true"
        } else {
            wrappedValue = false
        }
    }
}

extension KeyedDecodingContainer {
    /// A boolean the server left out (or sent as null) is false.
    func decode(_ type: PlexBoolean.Type, forKey key: Key) throws -> PlexBoolean {
        try decodeIfPresent(type, forKey: key) ?? PlexBoolean(wrappedValue: false)
    }
}
