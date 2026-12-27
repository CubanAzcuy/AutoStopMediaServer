import CoreNavigation
import CorePresenter
import CoreStorageApi
import SdkApi
import SdkSession
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import XCTest

/// Who is signed in, as the test sets it.
final class FakeSignInManager: SignInManager, @unchecked Sendable {
    let graph = StateHolder<SessionGraph?>(nil)
    var resumable: SessionGraph?
    private(set) var signOuts = 0

    var signedIn: SessionGraph? { graph.value }
    var signOutNotice: String? { nil }
    func observeSignedIn() -> AsyncStream<SessionGraph?> { graph.values }
    func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func observeSignOutNotice() -> AsyncStream<String?> { AsyncStream { $0.finish() } }
    func signIn(_ active: AccountSession) async {}

    func signOut(notice: String?) async {
        signOuts += 1
        graph.value = nil
    }

    func rejected(_ active: AccountSession) async {}

    func resumeLastSession() async -> Bool {
        graph.value = resumable
        return resumable != nil
    }
}

/// Answers `libraries()` from `answers`, the last one for good.
final class FakeLibrary: LibraryApi, @unchecked Sendable {
    var answers: [ApiResult<[Library]>]
    private(set) var reads = 0
    private var error: ApiError { .notSupported(what: "browse") }

    init(_ answers: ApiResult<[Library]>...) { self.answers = answers }

    func libraries() async -> ApiResult<[Library]> {
        reads += 1
        return answers.count > 1 ? answers.removeFirst() : answers[0]
    }

    func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func search(query: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func details(itemId: String) async -> ApiResult<MediaItem> { .error(error) }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func extras(itemId: String) async -> ApiResult<[Extra]> { .error(error) }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> { .error(error) }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> { .error(error) }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?) async -> ApiResult<[PlaybackStream]> { .error(error) }
    func fetchHome() async -> ApiResult<Shelves> { .error(error) }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> { .error(error) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(error) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> { .error(error) }
}

func session(_ name: String, library: any LibraryApi) -> SessionGraph {
    SessionGraph(active: .owner(PrimaryAccountOwner(kind: .jellyfin, serverName: "Den",
                                                    session: Session(baseUrl: "http://den.media.example", accessToken: "token-\(name)",
                                                                     user: UserProfile(id: name, name: name, requiresPin: false)))),
                 library: library)
}

/// A presenter without a screen: events go in through the sink, as from the screen.
@MainActor
final class PresenterTester<P: Presenter> {
    let navigator = RecordingNavigator()
    private let lifecycle = Lifecycle(initial: .resumed)
    private let presenter: MoleculePresenter<Screen<P.State, P.Event>>
    private var states: [P.State] = []
    private var reading: Task<Void, Never>?

    init(owner: SimpleViewModelStoreOwner = SimpleViewModelStoreOwner(), _ make: @escaping () -> P) {
        presenter = presentHeadless { [navigator, lifecycle] in
            var screen: Screen<P.State, P.Event>?
            CompositionLocalProvider(LocalViewModelStoreOwner.provides(owner), LocalLifecycle.provides(lifecycle)) {
                screen = rememberPresenter(make).present(navigator: navigator)
            }
            return screen!
        }
        let values = presenter.values
        reading = Task { @MainActor [weak self] in for await next in values { self?.states.append(next.state) } }
    }

    func send(_ event: P.Event) { presenter.currentValue.eventSink(event) }
    func cover() { lifecycle.moveTo(.created) }
    func show() { lifecycle.moveTo(.resumed) }

    /// The next state for which `isIt` holds. If none comes the test fails instead of hanging.
    @discardableResult
    func state(file: StaticString = #filePath, line: UInt = #line, where isIt: (P.State) -> Bool) async throws -> P.State {
        for _ in 0 ..< 1200 {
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
}
