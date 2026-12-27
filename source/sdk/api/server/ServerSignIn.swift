/// A server reached with an account, and the session to use on it.
public struct ServerSignIn: Hashable, Sendable {
    public var server: ServerInfo
    public var session: Session

    public init(server: ServerInfo, session: Session) {
        self.server = server
        self.session = session
    }
}
