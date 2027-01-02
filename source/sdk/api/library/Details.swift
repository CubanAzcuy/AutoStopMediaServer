/// The signed-in user's state for an item. `resumePosition`: where they stopped part-way through,
/// nil if they haven't started (or finished it).
public struct UserData: Hashable, Sendable {
    public var played: Bool
    public var isFavorite: Bool
    public var resumePosition: Duration?

    public init(played: Bool = false, isFavorite: Bool = false, resumePosition: Duration? = nil) {
        self.played = played
        self.isFavorite = isFavorite
        self.resumePosition = resumePosition
    }

    public static let none = UserData()
}

/// Someone in the cast or crew. `role`: the character for an actor ("Ellen Ripley"), or nil.
public struct Person: Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: PersonKind
    public var role: String?
    public var imageUrl: String?

    public init(
        id: String,
        name: String,
        kind: PersonKind,
        role: String? = nil,
        imageUrl: String? = nil,
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.role = role
        self.imageUrl = imageUrl
    }
}

public enum PersonKind: Hashable, Sendable { case actor, director, writer, producer, other }

/// A chapter in the video: where it starts, its name, and a still from it.
public struct Chapter: Hashable, Sendable {
    public var start: Duration
    public var name: String?
    public var imageUrl: String?

    public init(start: Duration, name: String? = nil, imageUrl: String? = nil) {
        self.start = start
        self.name = name
        self.imageUrl = imageUrl
    }
}

/// A trailer hosted elsewhere (usually YouTube): a link to open, not a file on the server. Trailers
/// that are files on the server come as `Extra`s of kind `ExtraKind.trailer`.
public struct RemoteTrailer: Hashable, Sendable {
    public var url: String
    public var name: String?

    public init(url: String, name: String? = nil) {
        self.url = url
        self.name = name
    }
}

/// A bonus video on the server for an item: a trailer, featurette, deleted scene…
public struct Extra: Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: ExtraKind
    public var runtime: Duration?
    public var artwork: Artwork

    public init(
        id: String,
        name: String,
        kind: ExtraKind,
        runtime: Duration? = nil,
        artwork: Artwork = .none,
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.runtime = runtime
        self.artwork = artwork
    }
}

public enum ExtraKind: Hashable, Sendable {
    case trailer, behindTheScenes, featurette, deletedScene, interview, scene, short, clip, other
}
