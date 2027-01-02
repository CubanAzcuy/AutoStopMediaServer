import CoreStorageApi
import SafeDI
import SdkApi

/// Who's signed in: holds the signed-in user's `SessionGraph` (their APIs, tasks and search), or
/// nothing. The only place a SessionGraph is made or dropped. App-wide: one for the whole app.
///
/// - `signIn` after a sign-in, picking a saved user, or switching user. Always a new graph: the
///   last user's tasks and screens go with theirs.
/// - `signOut` to sign out.
/// - `rejected` when the server rejects the token (401): forgets the saved token, signs out, and
///   sends the server's address to `observeKickedOut` so the app shows that server's users.
///
/// Safe to call from any task.
public protocol SignInManager: Sendable {
    /// The signed-in user's graph, or nil when nobody is.
    var signedIn: SessionGraph? { get }

    /// `signedIn` now, then each change. The app shows Main from it.
    func observeSignedIn() -> AsyncStream<SessionGraph?>

    /// Addresses of servers that rejected the session, from now on. The app goes to their users.
    func observeKickedOut() -> AsyncStream<String>

    /// Why the last session ended, when it says ("Time's up"); cleared by the next sign-in.
    /// Accounts shows it.
    var signOutNotice: String? { get }

    func observeSignOutNotice() -> AsyncStream<String?>

    func signIn(_ active: AccountSession) async

    /// Ends the session; `notice` says why (shown on Accounts). An owner who signs out (no
    /// `notice`: nobody made them) is told to `SignOutCleanup`.
    func signOut(notice: String?) async

    func rejected(_ active: AccountSession) async

    /// Signs the last used saved user back in (their saved token; the server isn't asked, so it
    /// works offline). False when nothing is saved, when that user has a PIN (then it's asked for:
    /// the app shows the accounts), or when this TV has child profiles (any saved user has a sub
    /// account: nobody gets in without a PIN). For starting up, and for a screen restored after the
    /// app was stopped in the background (it comes back without a session).
    ///
    /// Only at the start of the app's run: once a session has started or ended, nobody is signed in
    /// on their own (false after a sign-out or a rejected token; true while someone is signed in,
    /// who stays).
    func resumeLastSession() async -> Bool
}

extension SignInManager {
    public func signOut() async { await signOut(notice: nil) }
}

@Instantiable(fulfillingAdditionalTypes: [SignInManager.self])
public actor DefaultSignInManager: SignInManager, Instantiable {
    /// One rejection; numbered, so the same server twice is two.
    private struct Kick: Equatable, Sendable {
        var number: Int
        var baseUrl: String
    }

    @Received let mediaApis: any MediaApis
    @Received let serverStore: any ServerStore
    @Received let accountLockStore: any AccountLockStore
    /// The signed-in server's headers for requests that don't add their own (pictures).
    @Received let serverAuth: ServerAuth
    @Received let signOutCleanup: any SignOutCleanup

    private let graph = StateHolder<SessionGraph?>(nil)
    private let notice = StateHolder<String?>(nil)
    private let kicks = StateHolder(Kick(number: 0, baseUrl: ""))

    /// A session has started or ended in this run of the app: nothing is resumed any more.
    private var hadSession = false

    public init(
        mediaApis: any MediaApis,
        serverStore: any ServerStore,
        accountLockStore: any AccountLockStore,
        serverAuth: ServerAuth,
        signOutCleanup: any SignOutCleanup = KeepsSavedSignIns(),
    ) {
        self.mediaApis = mediaApis
        self.serverStore = serverStore
        self.accountLockStore = accountLockStore
        self.serverAuth = serverAuth
        self.signOutCleanup = signOutCleanup
    }

    public nonisolated var signedIn: SessionGraph? { graph.value }

    public nonisolated func observeSignedIn() -> AsyncStream<SessionGraph?> { graph.values }

    public nonisolated var signOutNotice: String? { notice.value }

    public nonisolated func observeSignOutNotice() -> AsyncStream<String?> { notice.values }

    public nonisolated func observeKickedOut() -> AsyncStream<String> {
        let kicksFromNow = kicks.values.dropFirst()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let forwarding = Task {
                for await kick in kicksFromNow { continuation.yield(kick.baseUrl) }
                continuation.finish()
            }
            continuation.onTermination = { _ in forwarding.cancel() }
        }
    }

    public func signIn(_ active: AccountSession) {
        start(active)
    }

    public func signOut(notice: String?) async {
        let last = graph.value?.active
        serverAuth.signedOut()
        startOver(nil, notice: notice)
        // A sub account signing out leaves its parent's sign-in, which it needs; so does a session
        // the app ended itself.
        guard notice == nil, case .owner = last, let last else { return }
        // Whoever asked may be cancelled with its screen: finish all the same.
        let cleanup = signOutCleanup
        await Task { await cleanup.ownerSignedOut(baseUrl: last.baseUrl) }.value
    }

    public func resumeLastSession() async -> Bool {
        if hadSession { return graph.value != nil }
        guard let last = try? await serverStore.lastSession() else { return false }
        if await hasPin(last.user) { return false }
        if await hasChildProfiles() { return false }
        // Someone may have signed in or out while the saved session was being read: theirs stands.
        if !hadSession { start(.owner(PrimaryAccountOwner(server: last.server, user: last.user))) }
        return graph.value != nil
    }

    public func rejected(_ active: AccountSession) async {
        // Only if it's still the signed-in session: a late 401 from a user we've switched away from
        // is ignored.
        guard let turnedDown = graph.value, turnedDown.active == active else { return }
        // The call that was rejected may be cancelled with its screen: finish all the same.
        if let user = active.user {
            let store = serverStore
            await Task { try? await store.removeUser(baseUrl: active.baseUrl, userId: user.id) }
                .value
        }
        // Several calls can be rejected at once: only the first ends the session and says so.
        guard graph.value === turnedDown else { return }
        serverAuth.signedOut()
        startOver(nil, notice: nil)
        kicks.update { kick in kick = Kick(number: kick.number + 1, baseUrl: active.baseUrl) }
    }

    private func start(_ active: AccountSession) {
        serverAuth.signedIn(baseUrl: active.session.baseUrl, headers: pictureHeaders(active))
        startOver(makeGraph(active), notice: nil)
    }

    private func makeGraph(_ active: AccountSession) -> SessionGraph {
        let session = active.session
        let library = mediaApis.library(
            kind: active.kind,
            session: { session },
            onUnauthorized: { [weak self] in await self?.rejected(active) },
            ceiling: active.ageLimit.flatMap(RatingCeiling.forAge),
        )
        return SessionGraph(active: active, library: library)
    }

    private func hasPin(_ user: SavedUser) async -> Bool {
        do {
            return try await accountLockStore.pin(baseUrl: user.baseUrl, userId: user.userId) != nil
        } catch { return true }
    }

    /// Whether any saved user on any saved server has a sub account; true too when that can't be
    /// read.
    private func hasChildProfiles() async -> Bool {
        do {
            for server in try await serverStore.servers() {
                for user in try await serverStore.users(baseUrl: server.baseUrl) {
                    // swiftlint:disable:next for_where - where cannot try or await
                    if try await
                        !accountLockStore.subAccounts(
                            baseUrl: server.baseUrl,
                            parentUserId: user.userId,
                        )
                        .isEmpty
                    {
                        return true
                    }
                }
            }
            return false
        } catch {
            return true
        }
    }

    /// `next` is the session now, with `notice` saying why the last one ended; what the last one
    /// had running is stopped.
    private func startOver(_ next: SessionGraph?, notice why: String?) {
        let last = graph.value
        hadSession = true
        notice.value = why
        graph.value = next
        last?.sessionScope.cancel()
    }

    /// Jellyfin's pictures are public; Plex's need the token, sent as a header and never in the
    /// URL.
    private func pictureHeaders(_ active: AccountSession) -> [String: String] {
        switch active.kind {
            case .plex: ["X-Plex-Token": active.session.accessToken]
            case .jellyfin: [:]
        }
    }
}
