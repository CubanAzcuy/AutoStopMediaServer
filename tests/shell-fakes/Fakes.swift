import CoreNavigation
import CorePresenter
import CoreStorageApi
import DataLibraryApi
import Foundation
import SdkApi
import SdkSession
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime

/// Who is signed in, as the test sets it.
public final class FakeSignInManager: SignInManager, @unchecked Sendable {
    public let graph = StateHolder<SessionGraph?>(nil)
    public var resumable: SessionGraph?
    public private(set) var signOuts = 0
    public private(set) var notices: [String?] = []

    public init(_ signedIn: SessionGraph? = nil) { graph.value = signedIn }

    public var signedIn: SessionGraph? { graph.value }
    public var signOutNotice: String? { nil }
    public func observeSignedIn() -> AsyncStream<SessionGraph?> { graph.values }
    public func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    public func observeSignOutNotice() -> AsyncStream<String?> { AsyncStream { $0.finish() } }
    public func signIn(_ active: AccountSession) async {}

    public func signOut(notice: String?) async {
        signOuts += 1
        notices.append(notice)
        graph.value = nil
    }

    public func rejected(_ active: AccountSession) async {}

    public func resumeLastSession() async -> Bool {
        graph.value = resumable
        return resumable != nil
    }
}

/// The session's `LibraryApi`, which the presenters never call: they go through the repository.
private struct UnusedLibraryApi: LibraryApi {
    private var error: ApiError { .notSupported(what: "browse") }

    func libraries() async -> ApiResult<[Library]> { .error(error) }
    func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]> {
        .error(error)
    }
    func search(query: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func details(itemId: String) async -> ApiResult<MediaItem> { .error(error) }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func extras(itemId: String) async -> ApiResult<[Extra]> { .error(error) }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> { .error(error) }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> { .error(error) }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    { .error(error) }
    func fetchHome() async -> ApiResult<Shelves> { .error(error) }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> { .error(error) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(error) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        .error(error)
    }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> { .error(error) }
}

private let owner = PrimaryAccountOwner(
    kind: .jellyfin,
    serverName: "Den",
    session: Session(
        baseUrl: "http://den.media.example",
        accessToken: "token",
        user: UserProfile(
            id: "u1",
            name: "First",
            requiresPin: false,
            imageUrl: "http://den.media.example/u1.jpg",
        ),
    ),
)

public func ownerGraph(kind: ServerKind = .jellyfin) -> SessionGraph {
    var signedIn = owner
    signedIn.kind = kind
    return SessionGraph(active: .owner(signedIn), library: UnusedLibraryApi())
}

public func childGraph(look: SubAccountLook = .simple, timed: Bool = false, name: String = "Sam")
    -> SessionGraph
{
    let profile = SubProfile(
        id: "sub-1",
        name: name,
        maxAge: 8,
        look: look,
        timed: timed,
        allowance: timed ? .seconds(30 * 60) : nil,
    )
    return SessionGraph(
        active: .subAccount(SubAccountSession(owner: owner, subAccount: profile)),
        library: UnusedLibraryApi(),
    )
}

/// Answers from what the test sets; anything left nil fails.
public final class FakeLibraryRepository: LibraryRepository, @unchecked Sendable {
    public var home: ApiResult<Shelves> = .error(.timeout())
    public var all: [LibraryType: ApiResult<[MediaItem]>] = [:]
    public var favoriteAnswer: ApiResult<[MediaItem]> = .content([])
    public var randomMovies: ApiResult<[MediaItem]> = .content([])
    public var randomShows: ApiResult<[MediaItem]> = .content([])
    public var episodesAnswer: ApiResult<[MediaItem]> = .content([])
    public var played: Set<String> = []
    /// What each search finds; the words asked for are in `searches`.
    public var searchAnswer: @Sendable (String) async -> ApiResult<[MediaItem]> = { _ in
        .error(.notSupported(what: "browse"))
    }
    /// A show's episodes by its id; else `episodesAnswer` (unused unless set).
    public var episodesOf: [String: [MediaItem]] = [:]
    private var searched: [String] = []
    private var seriesAsked: [String] = []
    public var searches: [String] { lock.withLock { searched } }
    public var episodeAsks: [String] { lock.withLock { seriesAsked } }
    private let lock = NSLock()
    private var calls: [String] = []

    public init() {}

    public func asked(_ call: String) -> Int { lock.withLock { calls.filter { $0 == call }.count } }
    private func note(_ call: String) { lock.withLock { calls.append(call) } }
    private var unused: ApiError { .notSupported(what: "browse") }

    public func fetchHome() async -> ApiResult<Shelves> {
        note("home")
        return home
    }

    public func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> {
        note("all")
        return all[type] ?? .error(.timeout())
    }

    public func favorites() async -> ApiResult<[MediaItem]> { favoriteAnswer }
    public func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        note(type == .movies ? "random movies" : "random shows")
        return type == .movies ? randomMovies : randomShows
    }
    public func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { episodesAnswer }
    public func search(query: String) async -> ApiResult<[MediaItem]> {
        lock.withLock { searched.append(query) }
        return await searchAnswer(query)
    }
    public func details(itemId: String) async -> ApiResult<MediaItem> { .error(unused) }
    public func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        .error(unused)
    }
    public func extras(itemId: String) async -> ApiResult<[Extra]> { .error(unused) }
    public func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        lock.withLock { seriesAsked.append(seriesId) }
        return episodesOf[seriesId].map { .content($0) } ?? .error(unused)
    }
    public func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(unused) }
    public func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(unused) }
    public func possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
    ) async -> ApiResult<[PlaybackStream]> { .error(unused) }
    public func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> { .error(unused) }
    public func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        .error(unused)
    }
    public func reportPlayback(report: PlaybackReport) {}
    public func choice(itemId: String) async throws -> ItemChoice? { nil }
    public func saveChoice(itemId: String, choice: ItemChoice) async throws {}
    public func rewatched(limit: Int) async throws -> [MediaItem] { [] }
    public var playedThisSignIn: Set<String> { played }
}

/// A watch clock the test sets: `left` nil is an account without a time limit.
public final class FakeWatchClock: WatchClock, @unchecked Sendable {
    public let state: StateHolder<WatchSession>
    public var left: Duration?
    public private(set) var ended: [String] = []
    public private(set) var foundNothing = 0

    public init(left: Duration? = nil) {
        self.left = left
        state = StateHolder(
            left.map { .active(minutesLeft: Int($0.components.seconds / 60)) } ?? .unlimited
        )
    }

    public var session: WatchSession { state.value }
    public func observeSession() -> AsyncStream<WatchSession> { state.values }
    public func fits(_ length: Duration) -> Bool {
        left.map { TimeGrace.fits(length, $0) } ?? true
    }
    public func picked() {}

    public func nothingFits() {
        foundNothing += 1
        state.value = .ended(.nothingFits)
    }

    public func stopped() {}
    public func end(why: String) { ended.append(why) }
}

private struct NoEndingReports: EndingReports {
    func report(item: MediaItem, positionMs: Int64, onSaved: @escaping @Sendable () -> Void) {}
}

/// The same repository and clock for every session, unless `others` has one for a session.
public final class FakeLibraryProviders: LibraryProviders, @unchecked Sendable {
    public let repository: FakeLibraryRepository
    public let clock: FakeWatchClock
    public var others: [ObjectIdentifier: FakeLibraryRepository] = [:]

    public init(
        repository: FakeLibraryRepository = FakeLibraryRepository(),
        clock: FakeWatchClock = FakeWatchClock(),
    ) {
        self.repository = repository
        self.clock = clock
    }

    public func library(for graph: SessionGraph) -> SessionLibrary {
        SessionLibrary(
            repository: others[ObjectIdentifier(graph)] ?? repository,
            watchClock: clock,
            endingReports: NoEndingReports(),
        )
    }
}

/// A state that was waited for and did not come.
public struct StateDidNotCome: Error, CustomStringConvertible {
    public let description: String
}

/// A presenter without a screen: events go in through the sink, as from the screen.
@MainActor
public final class PresenterTester<P: Presenter> {
    public let navigator = RecordingNavigator()
    private let lifecycle = Lifecycle(initial: .resumed)
    private let presenter: MoleculePresenter<Screen<P.State, P.Event>>
    private var states: [P.State] = []
    private var reading: Task<Void, Never>?

    public init(_ make: @escaping () -> P) {
        let owner = SimpleViewModelStoreOwner()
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

    public func send(_ event: P.Event) { presenter.currentValue.eventSink(event) }
    public func cover() { lifecycle.moveTo(.created) }
    public func show() { lifecycle.moveTo(.resumed) }

    /// The next state for which `isIt` holds. If none comes it throws instead of hanging.
    @discardableResult
    public func state(
        file: StaticString = #filePath,
        line: UInt = #line,
        where isIt: (P.State) -> Bool,
    ) async throws -> P.State {
        for _ in 0..<600 {
            while !states.isEmpty {
                let next = states.removeFirst()
                if isIt(next) { return next }
            }
            if isIt(current) { return current }
            try await Task.sleep(for: .milliseconds(5))
        }
        throw StateDidNotCome(
            description: "\(file):\(line): that state did not come. The last one: \(current)"
        )
    }

    public var current: P.State { presenter.currentValue.state }
    public func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

    /// Waits until `changed` holds, then settles once more, so that anything that should not follow
    /// has had its chance to.
    public func settle(until changed: () -> Bool) async throws {
        try await waitUntil(changed)
        try await settle()
    }
}

/// Waits until `condition` holds, for a change that follows on another task or after the next
/// composition: on a busy machine one pause is not always enough. It gives up after some seconds,
/// and the assertion that follows says what is wrong.
@MainActor
public func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<1000 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
}
