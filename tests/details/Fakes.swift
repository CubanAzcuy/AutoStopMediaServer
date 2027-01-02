import CoreStorageApi
import DataLibraryApi
import FeatureDetailsApi
import FeatureShellFakes
import Foundation
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession

/// What the title pages ask the library: answers as the test sets them.
final class DetailsRepository: LibraryRepository, @unchecked Sendable {
    var titles: [String: ApiResult<MediaItem>] = [:]
    var similarAnswer: ApiResult<[MediaItem]> = .content([])
    var extrasAnswer: ApiResult<[Extra]> = .content([])
    var episodesAnswer: ApiResult<[MediaItem]> = .content([])
    var playedAnswer: ApiResult<Void> = .content(())
    var favoriteAnswer: ApiResult<Void> = .content(())
    var choices: [String: ItemChoice] = [:]
    private var held: Set<String> = []
    private let lock = NSLock()
    private var calls: [String] = []

    func asked(_ call: String) -> Int { lock.withLock { calls.filter { $0 == call }.count } }
    private func note(_ call: String) { lock.withLock { calls.append(call) } }
    /// "extras", "similar" or "episodes": not answered until `release`.
    func hold(_ requests: String...) { lock.withLock { held.formUnion(requests) } }
    func release(_ requests: String...) { lock.withLock { held.subtract(requests) } }

    private func waitWhileHeld(_ request: String) async {
        while lock.withLock({ held.contains(request) }) && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    private var unused: ApiError { .notSupported(what: "browse") }

    func details(itemId: String) async -> ApiResult<MediaItem> {
        note("details")
        return titles[itemId] ?? .error(.timeout())
    }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        await waitWhileHeld("similar")
        return similarAnswer
    }
    func extras(itemId: String) async -> ApiResult<[Extra]> {
        await waitWhileHeld("extras")
        return extrasAnswer
    }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        await waitWhileHeld("episodes")
        return episodesAnswer
    }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        note("setPlayed \(itemId) \(played)")
        return playedAnswer
    }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        note("setFavorite \(itemId) \(favorite)")
        return favoriteAnswer
    }
    func choice(itemId: String) async throws -> ItemChoice? { lock.withLock { choices[itemId] } }
    func saveChoice(itemId: String, choice: ItemChoice) async throws {
        lock.withLock { choices[itemId] = choice }
    }
    func saved(_ itemId: String) -> ItemChoice? { lock.withLock { choices[itemId] } }

    func fetchHome() async -> ApiResult<Shelves> { .error(unused) }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> { .error(unused) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(unused) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        .error(unused)
    }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(unused) }
    func search(query: String) async -> ApiResult<[MediaItem]> { .error(unused) }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(unused) }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(unused) }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    { .error(unused) }
    func reportPlayback(report: PlaybackReport) {}
    func rewatched(limit: Int) async throws -> [MediaItem] { [] }
    var playedThisSignIn: Set<String> { [] }
}

private struct NoReports: EndingReports {
    func report(item: MediaItem, positionMs: Int64, onSaved: @escaping @Sendable () -> Void) {}
}

final class DetailsProviders: LibraryProviders, @unchecked Sendable {
    let repository: DetailsRepository
    let clock: FakeWatchClock

    init(repository: DetailsRepository, clock: FakeWatchClock) {
        self.repository = repository
        self.clock = clock
    }

    func library(for graph: SessionGraph) -> SessionLibrary {
        SessionLibrary(repository: repository, watchClock: clock, endingReports: NoReports())
    }
}

/// Opens nothing unless `opens`; keeps what it was asked.
final class FakeLinks: ExternalLinks {
    var opens = false
    private(set) var asked: [String] = []

    func open(_ url: String) -> Bool {
        asked.append(url)
        return opens
    }
}

/// Common Sense as far as a title's page uses it: the pages linked by hand.
final class FakeCommonSenseSync: CommonSenseSync, @unchecked Sendable {
    var pages: [String] = []

    var progress: SyncProgress { .idle }
    func observeProgress() -> AsyncStream<SyncProgress> { AsyncStream { $0.finish() } }
    func start() {}
    func resume() {}
    func linkPage(itemId: String, pageUrl: String) { pages.append(pageUrl) }
    func pageLookup(itemId: String) -> AsyncStream<PageLookup> { AsyncStream { $0.finish() } }
}

private struct NoRatings: CommonSenseRatings {
    func review(itemId: String) -> AsyncStream<CommonSenseReview?> { AsyncStream { $0.finish() } }
    func library() -> AsyncStream<[RatedTitle]> { AsyncStream { $0.finish() } }
    func ownAge(itemId: String) -> AsyncStream<Int?> { AsyncStream { $0.finish() } }
    func setOwnAge(itemId: String, age: Int?) async throws {}
}

final class FakeCommonSense: CommonSenseProviders, @unchecked Sendable {
    let sync = FakeCommonSenseSync()

    func commonSense(for graph: SessionGraph) -> SessionCommonSense {
        SessionCommonSense(sync: sync, ratings: NoRatings())
    }
}
