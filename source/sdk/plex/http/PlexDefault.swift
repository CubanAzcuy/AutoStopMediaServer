/// What a field reads as when the server leaves it out.
protocol PlexDefaultable: Decodable, Equatable {
    static var plexDefault: Self { get }
}

extension String: PlexDefaultable {
    static var plexDefault: String { "" }
}

extension Int: PlexDefaultable {
    static var plexDefault: Int { 0 }
}

extension Int64: PlexDefaultable {
    static var plexDefault: Int64 { 0 }
}

extension Array: PlexDefaultable where Element: Decodable & Equatable {
    static var plexDefault: [Element] { [] }
}

/// A field a server may leave out (or send as null).
@propertyWrapper
struct PlexDefault<Value: PlexDefaultable & Sendable>: Decodable, Equatable, Sendable {
    var wrappedValue: Value

    init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }

    init(from decoder: any Decoder) throws {
        wrappedValue = try decoder.singleValueContainer().decode(Value.self)
    }
}

extension KeyedDecodingContainer {
    func decode<Value: PlexDefaultable & Sendable>(
        _ type: PlexDefault<Value>.Type,
        forKey key: Key,
    ) throws -> PlexDefault<Value> {
        try decodeIfPresent(type, forKey: key) ?? PlexDefault(wrappedValue: Value.plexDefault)
    }
}
