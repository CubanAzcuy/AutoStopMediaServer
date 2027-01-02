import SdkApi

/// A server the user added.
public struct SavedServer: Codable, Hashable, Sendable {
    public var baseUrl: String
    public var kind: ServerKind
    public var name: String
    public var addedAtMillis: Int64
    public var lastUsedAtMillis: Int64

    public init(
        baseUrl: String,
        kind: ServerKind,
        name: String,
        addedAtMillis: Int64,
        lastUsedAtMillis: Int64,
    ) {
        self.baseUrl = baseUrl
        self.kind = kind
        self.name = name
        self.addedAtMillis = addedAtMillis
        self.lastUsedAtMillis = lastUsedAtMillis
    }
}

/// A user signed in on `baseUrl`. `accessToken` is that user's session.
public struct SavedUser: Codable, Hashable, Sendable {
    public var baseUrl: String
    public var userId: String
    public var userName: String
    /// Avatar URL, ready to load; nil if they haven't set one.
    public var imageUrl: String?
    public var accessToken: String
    public var lastUsedAtMillis: Int64

    public init(
        baseUrl: String,
        userId: String,
        userName: String,
        imageUrl: String?,
        accessToken: String,
        lastUsedAtMillis: Int64,
    ) {
        self.baseUrl = baseUrl
        self.userId = userId
        self.userName = userName
        self.imageUrl = imageUrl
        self.accessToken = accessToken
        self.lastUsedAtMillis = lastUsedAtMillis
    }
}

/// The last sign-in on any server, with what's needed to resume it.
public struct SavedSession: Hashable, Sendable {
    public var server: SavedServer
    public var user: SavedUser

    public init(server: SavedServer, user: SavedUser) {
        self.server = server
        self.user = user
    }
}

/// Saved servers and their signed-in users. Every call runs off the main thread; the `observe`
/// streams give the current rows and again whenever their table changes, so a screen showing them
/// stays current.
public protocol ServerStore: Sendable {
    // --- servers ---

    /// Every saved server, most recently used first.
    func observeServers() -> AsyncStream<[SavedServer]>

    func servers() async throws -> [SavedServer]

    func server(baseUrl: String) async throws -> SavedServer?

    func hasServers() async throws -> Bool

    /// Adds the server, or updates its kind/name if it's already saved. Its users are kept.
    func saveServer(baseUrl: String, kind: ServerKind, name: String) async throws

    /// Removes the server, every user signed in on it and everything saved for it.
    func removeServer(baseUrl: String) async throws

    // --- users ---

    /// The users signed in on `baseUrl`, most recently used first.
    func observeUsers(baseUrl: String) -> AsyncStream<[SavedUser]>

    func users(baseUrl: String) async throws -> [SavedUser]

    /// Stores a sign-in (new user, or a new token for one already saved) and marks both the user
    /// and its server as just used. The server must already be saved (`saveServer`).
    func saveUser(
        baseUrl: String,
        userId: String,
        userName: String,
        imageUrl: String?,
        accessToken: String,
    ) async throws

    /// Marks a saved user (and its server) as just used, e.g. when switching to them.
    func touchUser(baseUrl: String, userId: String) async throws

    /// Signs a user out: forgets their token and their saved library (PINs, sub accounts and the
    /// rest stay).
    func removeUser(baseUrl: String, userId: String) async throws

    /// The most recent sign-in on any server, or nil if nobody is signed in.
    func lastSession() async throws -> SavedSession?
}
