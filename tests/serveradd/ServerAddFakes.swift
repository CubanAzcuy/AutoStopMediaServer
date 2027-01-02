import CoreNavigation
import CorePresenter
import CoreStorageApi
import FeatureServerAddApi
import SdkApi
import SdkSession
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import XCTest

@testable import FeatureServerAddImpl

let denAddress = "http://media.example"
let den = ServerInfo(name: "Den", version: "1.0", baseUrl: denAddress)
let ana = UserProfile(id: "user-1", name: "Ana", requiresPin: false)

/// Fake server APIs: each call answers what the test set, and `holds` keeps an answer back until
/// `release`.
class FakeServer: ServerApi, @unchecked Sendable {
    let kind: ServerKind
    var connectError: ApiError?
    var startError: ApiError?
    /// What the next checks answer; after them "not approved yet", or the session once `approved`.
    var checkErrors: [ApiError] = []
    var approved = false
    var accountServerList: [AccountServer] = []
    var holdsChecks = false
    /// Ids of account servers that don't answer.
    var unreachableServers: Set<String> = []
    /// Account connects wait for `release`.
    var holdsConnects = false
    private(set) var connected: [String] = []
    private(set) var startedCodes = 0
    private(set) var checks = 0
    private(set) var connectedServers: [String] = []
    private var held: [CheckedContinuation<Void, Never>] = []

    init(kind: ServerKind) { self.kind = kind }

    // Declared here so that the subclasses can override them: a protocol's default would win
    // otherwise.
    var signInFlow: SignInFlow { .addressFirst }
    func discover(window: Duration) -> AsyncStream<ApiResult<DiscoveredServer>> {
        AsyncStream { $0.finish() }
    }

    func connect(address: String) async -> ApiResult<ServerInfo> {
        connected.append(address)
        if let connectError { return .error(connectError) }
        return .content(ServerInfo(name: "Den", version: "1.0", baseUrl: address))
    }

    func startSignIn(server: ServerInfo?) async -> ApiResult<SignInChallenge> {
        if let startError { return .error(startError) }
        startedCodes += 1
        return .content(
            SignInChallenge(
                code: "CODE\(startedCodes)",
                pollId: "poll",
                url: "https://plex.tv/link",
                serverUrl: server?.baseUrl,
            )
        )
    }

    func checkSignIn(challenge: SignInChallenge) async -> ApiResult<Session?> {
        checks += 1
        if holdsChecks { await withCheckedContinuation { held.append($0) } }
        if !checkErrors.isEmpty { return .error(checkErrors.removeFirst()) }
        return .content(
            approved
                ? Session(
                    baseUrl: challenge.serverUrl ?? "https://plex.tv",
                    accessToken: "token-code",
                    user: ana,
                ) : nil
        )
    }

    func accountServers(account: Session) async -> ApiResult<[AccountServer]> {
        .content(accountServerList)
    }

    func connect(account: Session, server: AccountServer) async -> ApiResult<ServerSignIn> {
        connectedServers.append(server.id)
        if holdsConnects { await withCheckedContinuation { held.append($0) } }
        if unreachableServers.contains(server.id) {
            return .error(.unreachable(address: server.addresses.first ?? ""))
        }
        let info = ServerInfo(
            name: server.name,
            version: nil,
            baseUrl: server.addresses.first ?? "",
        )
        return .content(
            ServerSignIn(
                server: info,
                session: Session(
                    baseUrl: info.baseUrl,
                    accessToken: "token-\(server.id)",
                    user: ana,
                ),
            )
        )
    }

    func release() {
        holdsChecks = false
        holdsConnects = false
        for waiting in held { waiting.resume() }
        held = []
    }
}

final class FakeJellyfin: FakeServer, PasswordSignIn, @unchecked Sendable {
    var goodPassword = "secret"
    var found: [DiscoveredServer] = []

    init() { super.init(kind: .jellyfin) }

    func signIn(server: ServerInfo, name: String, password: String) async -> ApiResult<Session> {
        if name != "Ana" || password != goodPassword { return .error(.signInRejected(user: name)) }
        return .content(Session(baseUrl: server.baseUrl, accessToken: "token-password", user: ana))
    }

    override func discover(window: Duration) -> AsyncStream<ApiResult<DiscoveredServer>> {
        let servers = found
        return AsyncStream { continuation in
            for server in servers { continuation.yield(.content(server)) }
            continuation.finish()
        }
    }
}

final class FakePlex: FakeServer, @unchecked Sendable {
    init() { super.init(kind: .plex) }
    override var signInFlow: SignInFlow { .accountFirst }
}

struct FakeApis: MediaApis {
    let jellyfin: FakeJellyfin
    let plex: FakePlex

    func server(kind: ServerKind) -> any ServerApi { kind == .jellyfin ? jellyfin : plex }

    func library(
        kind: ServerKind,
        session: @escaping SessionProvider,
        onUnauthorized: @escaping @Sendable () async -> Void,
        ceiling: RatingCeiling?,
    ) -> any LibraryApi {
        fatalError("not used before sign-in")
    }
}

/// Records what was saved; `known` are the servers already saved.
final class FakeStore: ServerStore, @unchecked Sendable {
    var known: [SavedServer] = []
    private(set) var savedServers: [String] = []
    private(set) var savedTokens: [String] = []
    /// Addresses whose saving fails.
    var unsavable: Set<String> = []

    struct SaveFailed: Error {}

    func saveServer(baseUrl: String, kind: ServerKind, name: String) async throws {
        if unsavable.contains(baseUrl) { throw SaveFailed() }
        savedServers.append(baseUrl)
    }
    func saveUser(
        baseUrl: String,
        userId: String,
        userName: String,
        imageUrl: String?,
        accessToken: String,
    ) async throws {
        savedTokens.append(accessToken)
    }
    func server(baseUrl: String) async throws -> SavedServer? {
        known.first { $0.baseUrl == baseUrl }
    }
    func observeServers() -> AsyncStream<[SavedServer]> { AsyncStream { $0.finish() } }
    func servers() async throws -> [SavedServer] { known }
    func hasServers() async throws -> Bool { !known.isEmpty }
    func removeServer(baseUrl: String) async throws {}
    func observeUsers(baseUrl: String) -> AsyncStream<[SavedUser]> { AsyncStream { $0.finish() } }
    func users(baseUrl: String) async throws -> [SavedUser] { [] }
    func touchUser(baseUrl: String, userId: String) async throws {}
    func removeUser(baseUrl: String, userId: String) async throws {}
    func lastSession() async throws -> SavedSession? { nil }
}

final class FakeSignInManager: SignInManager, @unchecked Sendable {
    private(set) var started: [AccountSession] = []
    var signedIn: SessionGraph? { nil }
    var signOutNotice: String? { nil }
    func observeSignedIn() -> AsyncStream<SessionGraph?> { AsyncStream { $0.finish() } }
    func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func observeSignOutNotice() -> AsyncStream<String?> { AsyncStream { $0.finish() } }
    func signIn(_ active: AccountSession) async { started.append(active) }
    func signOut(notice: String?) async {}
    func rejected(_ active: AccountSession) async {}
    func resumeLastSession() async -> Bool { false }
}

/// Everything one test needs.
@MainActor
final class Setup {
    let jellyfin = FakeJellyfin()
    let plex = FakePlex()
    let store = FakeStore()
    let signIns = FakeSignInManager()

    func open(baseUrl: String? = nil) -> PresenterTester {
        let apis = FakeApis(jellyfin: jellyfin, plex: plex)
        let completeSignIn = CompleteSignIn(serverStore: store, signInManager: signIns)
        let store = store
        return PresenterTester {
            ServerAddPresenter(
                key: ServerAdd(baseUrl: baseUrl),
                mediaApis: apis,
                serverStore: store,
                completeSignIn: completeSignIn,
                pollInterval: .milliseconds(10),
                noticeTime: .milliseconds(900),
            )
        }
    }
}

/// A presenter without a screen.
@MainActor
final class PresenterTester {
    let navigator = RecordingNavigator()
    private let presenter: MoleculePresenter<Screen<ServerAddState, ServerAddEvent>>
    private var states: [ServerAddState] = []
    private var reading: Task<Void, Never>?

    init(_ make: @escaping () -> ServerAddPresenter) {
        let owner = SimpleViewModelStoreOwner()
        let saved = SaveableStateRegistry()
        let lifecycle = Lifecycle(initial: .resumed)
        presenter = presentHeadless { [navigator] in
            var screen: Screen<ServerAddState, ServerAddEvent>?
            CompositionLocalProvider(
                LocalSaveableStateRegistry.provides(saved),
                LocalViewModelStoreOwner.provides(owner),
                LocalLifecycle.provides(lifecycle),
            ) {
                screen = rememberPresenter(make).present(navigator: navigator)
            }
            return screen!
        }
        let values = presenter.values
        reading = Task { @MainActor [weak self] in
            for await screen in values { self?.states.append(screen.state) }
        }
    }

    func send(_ event: ServerAddEvent) { presenter.currentValue.eventSink(event) }

    var current: ServerAddState { presenter.currentValue.state }
    var panel: ServerAddPanel { current.panel }

    /// The next state for which `isIt` holds. If none comes the test fails instead of hanging.
    @discardableResult
    func state(
        file: StaticString = #filePath,
        line: UInt = #line,
        where isIt: (ServerAddState) -> Bool,
    ) async throws -> ServerAddState {
        for _ in 0..<600 {
            while !states.isEmpty {
                let next = states.removeFirst()
                if isIt(next) { return next }
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("That state did not come. The last one: \(current)", file: file, line: line)
        throw CancellationError()
    }

    func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }
    /// Pauses until `changed` holds, then once more: on a busy machine one pause is not always
    /// enough. If it never holds, the assertion after says so.
    func settle(until changed: () -> Bool) async throws {
        for _ in 0..<1000 where !changed() { try await Task.sleep(for: .milliseconds(5)) }
        try await settle()
    }
    func stop() {
        reading?.cancel()
        presenter.dispose()
    }
}

extension ServerAddPanel {
    var codeState: SignInCodePanelState? {
        if case .signInCode(let state) = self { state } else { nil }
    }
    var passwordState: SignInPasswordPanelState? {
        if case .signInPassword(let state) = self { state } else { nil }
    }
    var addressError: String? {
        if case .enterAddress(_, _, let error) = self { error } else { nil }
    }
    var ticked: Set<String>? {
        if case .accountServers(_, _, let ticked, _) = self { ticked } else { nil }
    }
    var accountServers: [DiscoveredServer]? {
        if case .accountServers(_, let servers, _, _) = self { servers } else { nil }
    }
    var listError: String? {
        if case .accountServers(_, _, _, let error) = self { error } else { nil }
    }
    var isEnterAddress: Bool { if case .enterAddress = self { true } else { false } }
}
