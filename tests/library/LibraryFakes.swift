import CoreStorageApi
import CoreStorageImpl
import DataLibraryApi
import Foundation
import SdkApi
import SdkSession
import XCTest

@testable import DataLibraryImpl

let den = "http://den.media.example"
let owner = LibraryOwner(baseUrl: den, userId: "u1")
let parentKey = AccountKey(baseUrl: den, accountId: "u1")
let childKey = AccountKey(baseUrl: den, accountId: "sub:mia")

/// The one `LibraryApi` for these tests. Set the answers a test needs; any call left unset answers
/// with an error that names it.
final class FakeLibraryApi: LibraryApi, @unchecked Sendable {
    var searchAnswer: [MediaItem]?
    /// What `details` answers for any id, unless `detailsById` has the id.
    var detailsAnswer: MediaItem?
    var detailsById: [String: MediaItem] = [:]
    var similarAnswer: [MediaItem]?
    var extrasAnswer: [Extra]?
    var episodesAnswer: [MediaItem]?
    var nextAnswer: MediaItem??
    var previousAnswer: MediaItem??
    var setPlayedAnswers = false
    /// Makes `setPlayed` wait until it is released.
    var setPlayedGate: Gate?
    var streamsAnswer: [PlaybackStream]?
    var homeAnswer: Shelves?
    var allAnswer: [MediaItem]?
    var randomAnswer: [MediaItem]?
    var randomEpisodesAnswer: [MediaItem]?
    var reportsAnswer = false

    private let lock = NSLock()
    private var asked: [String] = []
    private var sent: [PlaybackReport] = []
    private var counts: [Int] = []

    var detailsAsked: [String] { lock.withLock { asked } }
    var reports: [PlaybackReport] { lock.withLock { sent } }
    var randomCounts: [Int] { lock.withLock { counts } }

    private func answer<Value: Sendable>(_ value: Value?, _ call: String) -> ApiResult<Value> {
        value.map { .content($0) }
            ?? .error(.unknown(cause: "\(call) wasn't expected in this test"))
    }

    func libraries() async -> ApiResult<[Library]> { answer(nil, "libraries") }
    func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]> {
        answer(nil, "items")
    }
    func search(query: String) async -> ApiResult<[MediaItem]> { answer(searchAnswer, "search") }

    func details(itemId: String) async -> ApiResult<MediaItem> {
        lock.withLock { asked.append(itemId) }
        return answer(detailsById[itemId] ?? detailsAnswer, "details")
    }

    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        answer(similarAnswer, "similar")
    }
    func extras(itemId: String) async -> ApiResult<[Extra]> { answer(extrasAnswer, "extras") }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        answer(episodesAnswer, "episodes")
    }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        answer(nextAnswer, "nextEpisode")
    }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        answer(previousAnswer, "previousEpisode")
    }

    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        await setPlayedGate?.wait()
        return answer(setPlayedAnswers ? () : nil, "setPlayed")
    }

    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        answer(nil, "setFavorite")
    }

    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    {
        answer(streamsAnswer, "possibleStreams")
    }

    func fetchHome() async -> ApiResult<Shelves> { answer(homeAnswer, "fetchHome") }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> {
        answer(allAnswer, "fetchAll")
    }
    func favorites() async -> ApiResult<[MediaItem]> { answer(nil, "favorites") }

    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        lock.withLock { counts.append(count) }
        return answer(randomAnswer, "randomItems")
    }

    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> {
        answer(randomEpisodesAnswer, "randomEpisodes")
    }

    func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> {
        lock.withLock { sent.append(report) }
        return answer(reportsAnswer ? () : nil, "reportPlayback")
    }
}

/// Holds those who `wait` until `open`.
actor Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

/// Uptime that only moves when told to; the watch clock's sleeps are very short, so its checks keep
/// running.
final class HandClock: LibraryClock, @unchecked Sendable {
    private let lock = NSLock()
    private var passed = Duration.zero

    func advance(_ by: Duration) { lock.withLock { passed += by } }
    func uptime() -> Duration { lock.withLock { passed } }
    func nowMillis() -> Int64 { uptime().components.seconds * 1000 + 1 }
    func sleep(_ time: Duration) async throws { try await Task.sleep(for: .milliseconds(2)) }
}

final class FakeSignInManager: SignInManager, @unchecked Sendable {
    private let lock = NSLock()
    private var graph: SessionGraph?
    private var notices: [String?] = []

    var signedOut: [String?] { lock.withLock { notices } }
    var signedIn: SessionGraph? { lock.withLock { graph } }
    var signOutNotice: String? { nil }

    func use(_ next: SessionGraph) { lock.withLock { graph = next } }

    func observeSignedIn() -> AsyncStream<SessionGraph?> { AsyncStream { $0.finish() } }
    func observeKickedOut() -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func observeSignOutNotice() -> AsyncStream<String?> { AsyncStream { $0.finish() } }
    func signIn(_ active: AccountSession) async {}

    func signOut(notice: String?) async {
        lock.withLock {
            notices.append(notice)
            graph?.sessionScope.cancel()
            graph = nil
        }
    }

    func rejected(_ active: AccountSession) async {}
    func resumeLastSession() async -> Bool { false }
}

final class FakeTrakt: TraktSync, @unchecked Sendable {
    private let lock = NSLock()
    var linked: Set<AccountKey> = []
    var watchedBy: [AccountKey: TraktWatched] = [:]
    // swiftlint:disable:next large_tuple - a local grouping of values
    private var sentScrobbles: [(ScrobbleAction, TraktMedia, Double)] = []
    private var sentMarks: [(TraktMedia, Bool)] = []

    // swiftlint:disable:next large_tuple - a local grouping of values
    var scrobbles: [(ScrobbleAction, TraktMedia, Double)] { lock.withLock { sentScrobbles } }
    var marked: [(TraktMedia, Bool)] { lock.withLock { sentMarks } }

    func isLinked(account: AccountKey) async -> Bool { linked.contains(account) }

    func scrobble(
        account: AccountKey,
        action: ScrobbleAction,
        media: TraktMedia,
        progressPercent: Double,
    ) async {
        lock.withLock { sentScrobbles.append((action, media, progressPercent)) }
    }

    func setWatched(account: AccountKey, media: TraktMedia, watched: Bool) async {
        lock.withLock { sentMarks.append((media, watched)) }
    }

    func watched(account: AccountKey) async -> TraktWatched { watchedBy[account] ?? .nothing }
}

/// A saved library that can't be read.
struct BrokenCatalog: CatalogStore {
    struct Broken: Error {}

    func saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: [CatalogItem]) async throws {
        throw Broken()
    }
    func notLookedUp(owner: LibraryOwner) async throws -> [CatalogItem] { throw Broken() }
    func saveCommonSense(baseUrl: String, found: [String: CommonSenseReview], notFound: [String])
        async throws
    { throw Broken() }
    func saveCandidates(baseUrl: String, candidates: [String: [String]]) async throws {
        throw Broken()
    }
    func candidates(baseUrl: String) async throws -> [String: [String]] { throw Broken() }
    func clearCandidates(baseUrl: String) async throws { throw Broken() }
    func items(owner: LibraryOwner, itemIds: [String]) async throws -> [CatalogItem] {
        throw Broken()
    }
    func runtimes(owner: LibraryOwner) async throws -> [String: Int64] { throw Broken() }
    func ageFacts(owner: LibraryOwner) async throws -> [String: AgeFacts] { throw Broken() }
    func observeRatings(owner: LibraryOwner) -> AsyncStream<[CatalogRating]> {
        AsyncStream { $0.finish() }
    }
    func setOwnAge(baseUrl: String, itemId: String, age: Int?) async throws { throw Broken() }
    func observeOwnAge(baseUrl: String, itemId: String) -> AsyncStream<Int?> {
        AsyncStream { $0.finish() }
    }
    func observeCommonSense(baseUrl: String, itemId: String) -> AsyncStream<CommonSenseReview?> {
        AsyncStream { $0.finish() }
    }
}

// MARK: - Sessions

let parent = PrimaryAccountOwner(
    kind: .jellyfin,
    serverName: "Den",
    session: Session(
        baseUrl: den,
        accessToken: "token",
        user: UserProfile(id: "u1", name: "First", requiresPin: false, imageUrl: nil),
    ),
)

func ownerSession() -> AccountSession { .owner(parent) }

func childSession(maxAge: Int?, allowance: Duration? = nil, id: String = "mia") -> AccountSession {
    .subAccount(
        SubAccountSession(
            owner: parent,
            subAccount: SubProfile(
                id: id,
                name: "Child",
                maxAge: maxAge,
                look: .grid,
                timed: allowance != nil,
                allowance: allowance,
            ),
        )
    )
}

// MARK: - Making the repository

/// The stores on an in-memory database, and what makes sessions from them.
struct LibrarySetup {
    let catalog: SqlCatalogStore
    let items: SqlAccountItemStore
    let reports: SqlEndingReportStore
    let clock = HandClock()
    let trakt = FakeTrakt()
    let signInManager = FakeSignInManager()
    let providers: DefaultLibraryProviders

    init(catalogStore: (any CatalogStore)? = nil) async throws {
        let database = try StorageDatabase.inMemory()
        // The rows of an account and its library hang on the saved server and user.
        let servers = SqlServerStore(storageDatabase: database)
        try await servers.saveServer(baseUrl: den, kind: .jellyfin, name: "Den")
        try await servers.saveUser(
            baseUrl: den,
            userId: "u1",
            userName: "First",
            imageUrl: nil,
            accessToken: "token",
        )
        catalog = SqlCatalogStore(storageDatabase: database)
        items = SqlAccountItemStore(storageDatabase: database)
        reports = SqlEndingReportStore(storageDatabase: database)
        providers = DefaultLibraryProviders(
            signInManager: signInManager,
            catalogStore: catalogStore ?? catalog,
            accountItemStore: items,
            endingReportStore: reports,
            traktSync: trakt,
            libraryClock: clock,
        )
    }

    /// Signs in as `active` with `server` and returns what the app would get.
    func signIn(_ server: FakeLibraryApi, as active: AccountSession) -> SessionLibrary {
        let graph = SessionGraph(active: active, library: server)
        signInManager.use(graph)
        return providers.library(for: graph)
    }

    func repository(_ server: FakeLibraryApi, as active: AccountSession = ownerSession())
        -> DefaultLibraryRepository
    {
        // swiftlint:disable:next force_cast - a test: a crash is a failure
        signIn(server, as: active).repository as! DefaultLibraryRepository
    }

    /// The saved library the age tests read: m1 is rated PG but Common Sense says 12, and that
    /// counts. m2 is rated R but set to 10 by hand, and that counts over both, and over the
    /// server's ceiling.
    func saveAgeCatalog() async throws {
        try await catalog.saveLibrary(
            owner: owner,
            kind: .movie,
            items: [
                catalogItem("s1", nil), catalogItem("m4", "PG-13"), catalogItem("m1", "PG"),
                catalogItem("m2", "R"),
            ],
        )
        try await catalog.saveCommonSense(
            baseUrl: den,
            found: [
                "s1": review("s1", 4), "m4": review("m4", 7), "m1": review("m1", 12),
                "m2": review("m2", 15),
            ],
            notFound: [],
        )
        try await catalog.setOwnAge(baseUrl: den, itemId: "m2", age: 10)
    }

    /// A show, and Wanted (rated R) with `ownAge` set by hand (nil: none).
    func saveHandSetCatalog(ownAge: Int?) async throws {
        var wantedItem = catalogItem("m2", "R")
        wantedItem.title = "Wanted"
        wantedItem.sortName = "Wanted"
        try await catalog.saveLibrary(
            owner: owner,
            kind: .movie,
            items: [catalogItem("s1", "TV-Y"), wantedItem],
        )
        try await catalog.setOwnAge(baseUrl: den, itemId: "m2", age: ownAge)
    }
}

func catalogItem(_ itemId: String, _ officialRating: String?, runtimeMs: Int64? = nil)
    -> CatalogItem
{
    CatalogItem(
        itemId: itemId,
        kind: .movie,
        title: itemId,
        sortName: itemId,
        year: nil,
        overview: nil,
        genres: [],
        officialRating: officialRating,
        posterUrl: nil,
        runtimeMs: runtimeMs,
    )
}

func review(_ itemId: String, _ age: Int) -> CommonSenseReview {
    CommonSenseReview(
        url: "https://reviews.media.example/\(itemId)",
        title: itemId,
        year: nil,
        mediaType: nil,
        ageRecommendation: age,
        officialRating: nil,
        overallRating: nil,
        parentsSay: nil,
        kidsSay: nil,
        verdict: nil,
        contentAreas: [],
    )
}

func item(
    _ id: String,
    _ name: String,
    _ type: ItemType = .movie,
    rating: String? = nil,
    series: String? = nil,
    season: Int? = nil,
    episode: Int? = nil,
    runtime: Duration? = nil,
) -> MediaItem {
    MediaItem(
        id: id,
        name: name,
        year: nil,
        type: type,
        libraryId: nil,
        seasonNumber: season,
        episodeNumber: episode,
        seriesId: series,
        officialRating: rating,
        runtime: runtime,
    )
}

let testStream = PlaybackStream(method: .directPlay, format: .file, url: "\(den)/m1")

func playback(
    _ event: PlaybackEvent,
    _ minutes: Int,
    id: String = "m1",
    length: Int = 150,
    paused: Bool = false,
) -> PlaybackReport {
    PlaybackReport(
        itemId: id,
        event: event,
        position: .seconds(minutes * 60),
        duration: .seconds(length * 60),
        paused: paused,
        stream: testStream,
        versionId: nil,
        audioId: nil,
        subtitleId: nil,
    )
}

func minutes(_ count: Int) -> Duration { .seconds(count * 60) }

extension ApiResult {
    func value(file: StaticString = #filePath, line: UInt = #line) throws -> Value {
        if case .error(let error) = self { XCTFail("error: \(error)", file: file, line: line) }
        return try getOrThrow()
    }
}

extension ApiResult where Value == [MediaItem] {
    func names(file: StaticString = #filePath, line: UInt = #line) throws -> [String] {
        try value(file: file, line: line).map(\.name)
    }
}

/// Waits for something that happens on another task.
func eventually(
    _ what: String,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ condition: () async throws -> Bool,
) async throws {
    for _ in 0..<500 {
        if try await condition() { return }
        try await Task.sleep(for: .milliseconds(4))
    }
    XCTFail("never: \(what)", file: file, line: line)
}
