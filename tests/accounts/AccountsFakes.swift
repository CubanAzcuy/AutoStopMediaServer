import CoreNavigation
import CorePresenter
import CoreStorageApi
import DataAccountApi
import SdkApi
import SdkSession
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import XCTest

/// Accounts as scripted: each PIN try answers from `signInResults` and `parentResults`, in order.
final class FakeAccountRepository: AccountRepository, @unchecked Sendable {
    struct SignIn: Equatable {
        var userId: String
        var subAccountId: String?
        var pin: String?
        var allowance: Duration?
    }

    var saved: [ServerAccounts]
    var isBroken = false
    var signInResults: [SignInResult] = []
    var parentResults: [ParentPinCheck] = []
    private(set) var signIns: [SignIn] = []
    private(set) var parentPins: [String?] = []

    init(_ saved: [ServerAccounts]) { self.saved = saved }

    func accounts() async throws -> [ServerAccounts] {
        if isBroken { throw ApiError.unknown(cause: "broken") }
        return saved
    }

    func signIn(
        server: SavedServer,
        user: SavedUser,
        subAccount: SubAccount?,
        pin: String?,
        allowance: Duration?,
    ) async throws -> SignInResult {
        signIns.append(
            SignIn(
                userId: user.userId,
                subAccountId: subAccount?.id,
                pin: pin,
                allowance: allowance,
            )
        )
        return signInResults.isEmpty ? .signedIn : signInResults.removeFirst()
    }

    func checkParentPin(_ pin: String?, signingInAs: SavedUser?) async throws -> ParentPinCheck {
        parentPins.append(pin)
        return parentResults.isEmpty ? .passed : parentResults.removeFirst()
    }
}

final class FakeSignInManager: SignInManager, @unchecked Sendable {
    var graph: SessionGraph?
    var signOutNotice: String?

    var signedIn: SessionGraph? { graph }
    func observeSignedIn() -> AsyncStream<SessionGraph?> {
        AsyncStream { [graph] in
            $0.yield(graph)
            $0.finish()
        }
    }
    func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func observeSignOutNotice() -> AsyncStream<String?> {
        AsyncStream { [signOutNotice] in
            $0.yield(signOutNotice)
            $0.finish()
        }
    }
    func signIn(_ active: AccountSession) async {}
    func signOut(notice: String?) async {}
    func rejected(_ active: AccountSession) async {}
    func resumeLastSession() async -> Bool { false }
}

let den = SavedServer(
    baseUrl: "http://den.media.example",
    kind: .jellyfin,
    name: "Den",
    addedAtMillis: 0,
    lastUsedAtMillis: 0,
)
let attic = SavedServer(
    baseUrl: "http://attic.media.example",
    kind: .plex,
    name: "Attic",
    addedAtMillis: 0,
    lastUsedAtMillis: 0,
)

func savedUser(_ id: String, _ name: String) -> SavedUser {
    SavedUser(
        baseUrl: den.baseUrl,
        userId: id,
        userName: name,
        imageUrl: nil,
        accessToken: "token-\(id)",
        lastUsedAtMillis: 0,
    )
}

/// A presenter without a screen: events go in through the sink, as from the screen.
@MainActor
final class PresenterTester<P: Presenter> {
    let navigator = RecordingNavigator()
    private let lifecycle = Lifecycle(initial: .resumed)
    private let presenter: MoleculePresenter<Screen<P.State, P.Event>>
    private var states: [P.State] = []
    private var reading: Task<Void, Never>?

    init(owner: SimpleViewModelStoreOwner = SimpleViewModelStoreOwner(), _ make: @escaping () -> P)
    {
        presenter = presentHeadless { [navigator, lifecycle] in
            var screen: Screen<P.State, P.Event>?
            CompositionLocalProvider(
                LocalViewModelStoreOwner.provides(owner),
                LocalLifecycle.provides(lifecycle),
            ) {
                screen = rememberPresenter(make).present(navigator: navigator)
            }
            return screen!
        }
        let values = presenter.values
        reading = Task { @MainActor [weak self] in
            for await next in values { self?.states.append(next.state) }
        }
    }

    func send(_ event: P.Event) { presenter.currentValue.eventSink(event) }
    func cover() { lifecycle.moveTo(.created) }
    func show() { lifecycle.moveTo(.resumed) }

    /// The next state for which `isIt` holds. If none comes the test fails instead of hanging.
    @discardableResult
    func state(file: StaticString = #filePath, line: UInt = #line, where isIt: (P.State) -> Bool)
        async throws -> P.State
    {
        for _ in 0..<1200 {
            while !states.isEmpty {
                let next = states.removeFirst()
                if isIt(next) { return next }
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("That state did not come. The last one: \(current)", file: file, line: line)
        throw CancellationError()
    }

    var current: P.State { presenter.currentValue.state }
    func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }
    /// Pauses until `changed` holds, then once more: on a busy machine one pause is not always
    /// enough. If it never holds, the assertion after says so.
    func settle(until changed: () -> Bool) async throws {
        for _ in 0..<1000 where !changed() { try await Task.sleep(for: .milliseconds(5)) }
        try await settle()
    }
}
