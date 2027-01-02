/// A signed-in connection to a server. `user` is who it's signed in as, or nil if the server didn't
/// say. A Plex account sign-in before a server is picked has plex.tv as `baseUrl`.
public struct Session: Hashable, Sendable {
    public var baseUrl: String
    public var accessToken: String
    public var user: UserProfile?

    public init(baseUrl: String, accessToken: String, user: UserProfile?) {
        self.baseUrl = baseUrl
        self.accessToken = accessToken
        self.user = user
    }

    public var userId: String? { user?.id }
}

/// Where a session-bound API (LibraryApi) gets its session: read on every call, so it always uses
/// the current one.
public typealias SessionProvider = @Sendable () -> Session
