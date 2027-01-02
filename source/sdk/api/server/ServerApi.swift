/// Reaching a server and signing in to it: everything before there's a session. Stateless: each
/// call takes what it needs (the server, the challenge, the account), so nothing is remembered
/// between calls.
///
/// Every call returns an `ApiResult`: `content` with the value, or `error` with an `ApiError`
/// saying why. Calls don't throw.
public protocol ServerApi: Sendable {
    var kind: ServerKind { get }

    /// Which comes first for this kind of server. See `SignInFlow`. Default: the address.
    var signInFlow: SignInFlow { get }

    /// Servers of this kind answering on the local network, emitted as they reply. The stream
    /// completes normally after `window` (or sooner, once the search is done). It never throws: if
    /// the search fails, the last item is an `error`. Default: none.
    func discover(window: Duration) -> AsyncStream<ApiResult<DiscoveredServer>>

    /// Checks the server at `address` answers, and what it's called.
    func connect(address: String) async -> ApiResult<ServerInfo>

    /// Starts a code-based sign-in. The user enters `SignInChallenge.code` at
    /// `SignInChallenge.url`. `server`: the server to sign in to (`SignInFlow.addressFirst`); nil
    /// to sign in to the account first (`SignInFlow.accountFirst`).
    func startSignIn(server: ServerInfo?) async -> ApiResult<SignInChallenge>

    /// Polls the sign-in: nil until the user approves, then the `Session` (who signed in).
    func checkSignIn(challenge: SignInChallenge) async -> ApiResult<Session?>

    /// `SignInFlow.accountFirst` only: the servers the signed-in `account` can use. Default: none.
    func accountServers(account: Session) async -> ApiResult<[AccountServer]>

    /// `SignInFlow.accountFirst` only: connects to one of the `accountServers`, trying its
    /// addresses (same network first). Returns the server and the session to use on it. Default:
    /// not found.
    func connect(account: Session, server: AccountServer) async -> ApiResult<ServerSignIn>
}

extension ServerApi {
    public var signInFlow: SignInFlow { .addressFirst }

    public func discover(window: Duration) -> AsyncStream<ApiResult<DiscoveredServer>> {
        AsyncStream { $0.finish() }
    }

    /// `discover` for four seconds.
    public func discover() -> AsyncStream<ApiResult<DiscoveredServer>> {
        discover(window: .seconds(4))
    }

    public func accountServers(account: Session) async -> ApiResult<[AccountServer]> {
        .content([])
    }

    public func connect(account: Session, server: AccountServer) async -> ApiResult<ServerSignIn> {
        .error(.notFound(what: server.name))
    }
}
