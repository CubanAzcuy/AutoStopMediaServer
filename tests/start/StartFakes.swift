import CoreNavigation
import CorePresenter
import CoreStorageApi
import FeatureStartApi
import SdkApi
import SdkSession
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import XCTest

@testable import FeatureStartImpl

/// A startup check that answers when the test says.
final class HeldCheck: StartupCheck, @unchecked Sendable {
    private let lock = NSLock()
    private var answer: Result<StartDestination, ApiError>?

    init(_ answer: StartDestination? = nil, failing: Bool = false) {
        if let answer { self.answer = .success(answer) }
        if failing { self.answer = .failure(.unknown(cause: "no network")) }
    }

    func complete(_ destination: StartDestination) {
        lock.withLock { answer = .success(destination) }
    }

    func destination() async throws -> StartDestination {
        while true {
            if let answer = lock.withLock({ answer }) { return try answer.get() }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}

final class FakeServerStore: ServerStore, @unchecked Sendable {
    var has = false
    var isBroken = false

    func hasServers() async throws -> Bool {
        if isBroken { throw ApiError.unknown(cause: "broken") }
        return has
    }

    func observeServers() -> AsyncStream<[SavedServer]> { AsyncStream { $0.finish() } }
    func servers() async throws -> [SavedServer] { [] }
    func server(baseUrl: String) async throws -> SavedServer? { nil }
    func saveServer(baseUrl: String, kind: ServerKind, name: String) async throws {}
    func removeServer(baseUrl: String) async throws {}
    func observeUsers(baseUrl: String) -> AsyncStream<[SavedUser]> { AsyncStream { $0.finish() } }
    func users(baseUrl: String) async throws -> [SavedUser] { [] }
    func saveUser(
        baseUrl: String,
        userId: String,
        userName: String,
        imageUrl: String?,
        accessToken: String,
    ) async throws {}
    func touchUser(baseUrl: String, userId: String) async throws {}
    func removeUser(baseUrl: String, userId: String) async throws {}
    func lastSession() async throws -> SavedSession? { nil }
}

final class FakeSignInManager: SignInManager, @unchecked Sendable {
    var resumes = false

    var signedIn: SessionGraph? { nil }
    var signOutNotice: String? { nil }
    func observeSignedIn() -> AsyncStream<SessionGraph?> { AsyncStream { $0.finish() } }
    func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func observeSignOutNotice() -> AsyncStream<String?> { AsyncStream { $0.finish() } }
    func signIn(_ active: AccountSession) async {}
    func signOut(notice: String?) async {}
    func rejected(_ active: AccountSession) async {}
    func resumeLastSession() async -> Bool { resumes }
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
