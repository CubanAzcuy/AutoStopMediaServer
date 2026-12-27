public struct Library: Hashable, Sendable {
    public var id: String
    public var name: String
    public var type: LibraryType

    public init(id: String, name: String, type: LibraryType) {
        self.id = id
        self.name = name
        self.type = type
    }
}

/// The kinds of library shown. Music and other libraries are left out.
public enum LibraryType: Hashable, Sendable { case movies, shows }
