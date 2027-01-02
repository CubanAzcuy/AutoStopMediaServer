import CoreAiApi
import CoreStorageApi
import CoreStorageImpl
import Foundation
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession

@testable import IntegrationsCommonSenseImpl

let owner = LibraryOwner(baseUrl: "http://den.media.example", userId: "u1")

func catalogItem(_ id: String, _ title: String, year: Int? = 2015, kind: CatalogKind = .movie)
    -> CatalogItem
{
    CatalogItem(
        itemId: id,
        kind: kind,
        title: title,
        sortName: title,
        year: year,
        overview: nil,
        genres: [],
        officialRating: nil,
        posterUrl: nil,
    )
}

func review(
    _ slug: String,
    title: String,
    year: Int? = 2015,
    age: Int? = 8,
    mediaType: String? = "movie",
) -> CommonSenseReview {
    CommonSenseReview(
        url: "https://www.commonsensemedia.org/movie-reviews/\(slug)",
        title: title,
        year: year,
        mediaType: mediaType,
        ageRecommendation: age,
        officialRating: nil,
        overallRating: nil,
        parentsSay: nil,
        kidsSay: nil,
        verdict: nil,
        contentAreas: [],
    )
}

/// An in-memory catalog holding `items` as the owner's movies.
func catalog(_ items: [CatalogItem]) async throws -> SqlCatalogStore {
    let database = try StorageDatabase.inMemory()
    let servers = SqlServerStore(storageDatabase: database)
    try await servers.saveServer(baseUrl: owner.baseUrl, kind: .jellyfin, name: "Den")
    try await servers.saveUser(
        baseUrl: owner.baseUrl,
        userId: owner.userId,
        userName: "First",
        imageUrl: nil,
        accessToken: "token",
    )
    let store = SqlCatalogStore(storageDatabase: database)
    try await store.saveLibrary(owner: owner, kind: .movie, items: items)
    return store
}

struct NoAnswer: Error, CustomStringConvertible {
    var description: String { "no network" }
}

/// Answers each check with the next of `answers` for that lookup (the last one stays).
final class FakeCommonSenseApi: CommonSenseApi, @unchecked Sendable {
    private let lock = NSLock()
    private var titleRuns: [[String]] = []
    private var pageRuns: [[String]] = []
    private var stoppedRuns: [String] = []
    private var checkCount = 0
    var titleAnswers: [LookupProgress] = []
    var pageAnswers: [LookupProgress] = []
    /// How many of the next calls fail.
    var failures = 0
    /// What they fail with.
    var failure: any Error = NoAnswer()

    var started: [[String]] { lock.withLock { titleRuns } }
    var startedPages: [[String]] { lock.withLock { pageRuns } }
    var stopped: [String] { lock.withLock { stoppedRuns } }
    var checks: Int { lock.withLock { checkCount } }

    private func fail() throws {
        try lock.withLock {
            if failures > 0 {
                failures -= 1
                throw failure
            }
        }
    }

    func start(titles: [String]) async throws -> CommonSenseLookup {
        try fail()
        lock.withLock { titleRuns.append(titles) }
        return CommonSenseLookup(id: "titles", resultsId: "titles-data")
    }

    func startPages(pages: [String]) async throws -> CommonSenseLookup {
        try fail()
        lock.withLock { pageRuns.append(pages) }
        return CommonSenseLookup(id: "pages", resultsId: "pages-data")
    }

    func check(lookup: CommonSenseLookup) async throws -> LookupProgress {
        try fail()
        return lock.withLock {
            checkCount += 1
            if lookup.id == "titles" {
                return titleAnswers.count > 1
                    ? titleAnswers.removeFirst()
                    : titleAnswers.first ?? LookupProgress(matches: [], state: .running)
            }
            return pageAnswers.count > 1
                ? pageAnswers.removeFirst()
                : pageAnswers.first ?? LookupProgress(matches: [], state: .running)
        }
    }

    func stop(lookup: CommonSenseLookup) async throws {
        lock.withLock { stoppedRuns.append(lookup.id) }
    }
}

final class FakeLanguageModel: LanguageModel, @unchecked Sendable {
    let reply: String?
    private let lock = NSLock()
    private var asked: [String] = []
    var instructions: [String] { lock.withLock { asked } }

    init(reply: String? = nil) { self.reply = reply }

    var displayName: String { "Test model" }
    var downloadBytes: Int64 { 0 }
    var status: ModelStatus { .ready }
    var canAnswer: Bool { true }
    func observeStatus() -> AsyncStream<ModelStatus> { StateHolder(.ready).values }
    func startDownload() {}
    func unload() async {}

    func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String? {
        lock.withLock { asked.append(instruction) }
        return reply
    }
}

/// Waits until `holds`, up to a few seconds.
func waitFor(_ holds: () async throws -> Bool) async throws -> Bool {
    for _ in 0..<600 {
        if try await holds() { return true }
        try await Task.sleep(for: .milliseconds(5))
    }
    return false
}
