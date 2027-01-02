import CoreStorageApi
import DataLibraryApi
import FeatureShellFakes
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession
import XCTest

@testable import IntegrationsCommonSenseImpl

private let heat = catalogItem("m1", "Heat", year: 1995)
private let page = "https://www.commonsensemedia.org/movie-reviews/heat"

final class ProvidersTests: XCTestCase {
    private let api = FakeCommonSenseApi()
    private let repository = FakeLibraryRepository()

    private func session(_ graph: SessionGraph, store: any CatalogStore) -> SessionCommonSense {
        let queue = CommonSenseWorkQueue(
            worker: CommonSenseWorker(
                catalog: store,
                commonSense: api,
                model: FakeLanguageModel(),
                runStore: InMemoryCommonSenseRunStore(),
                checkEvery: .milliseconds(1),
                retryAfter: .milliseconds(1),
            )
        )
        return SessionCommonSense(
            sync: DefaultCommonSenseSync(library: repository, active: graph.active, queue: queue),
            ratings: DefaultCommonSenseRatings(active: graph.active, catalog: store),
        )
    }

    func testASyncLoadsTheListsThenLooksThemUp() async throws {
        repository.all = [.movies: .content([]), .shows: .content([])]
        api.titleAnswers = [
            LookupProgress(
                matches: [
                    CommonSenseMatch(
                        query: "Heat",
                        review: review("heat", title: "Heat", year: 1995),
                    )
                ],
                state: .finished,
            )
        ]
        let commonSense = session(ownerGraph(), store: try await catalog([heat]))
        XCTAssertEqual(commonSense.sync.progress, .idle)
        commonSense.sync.start()
        commonSense.sync.start()
        let done = try await waitFor { commonSense.sync.progress == .done(rated: 1, total: 1) }
        XCTAssertTrue(done, "\(commonSense.sync.progress)")
        XCTAssertEqual(repository.asked("all"), 2)
        XCTAssertEqual(api.started, [["Heat"]])
    }

    func testAListThatDoesntLoadStopsTheSync() async throws {
        let commonSense = session(ownerGraph(), store: try await catalog([heat]))
        commonSense.sync.start()
        let reason = "couldn't load your library: \(ApiError.timeout().message)"
        let failed = try await waitFor { commonSense.sync.progress == .failed(reason: reason) }
        XCTAssertTrue(failed, "\(commonSense.sync.progress)")
        XCTAssertTrue(api.started.isEmpty)
    }

    func testResumeStartsNothingNew() async throws {
        let commonSense = session(ownerGraph(), store: try await catalog([heat]))
        commonSense.sync.resume()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(commonSense.sync.progress, .idle)
        XCTAssertTrue(api.started.isEmpty)
    }

    func testAPageByHandIsFollowed() async throws {
        let commonSense = session(ownerGraph(), store: try await catalog([heat]))
        api.pageAnswers = [
            LookupProgress(
                matches: [CommonSenseMatch(query: page, review: review("heat", title: "Heat"))],
                state: .finished,
            )
        ]
        var lookups = commonSense.sync.pageLookup(itemId: "m1").makeAsyncIterator()
        let before = await lookups.next()
        XCTAssertEqual(before, PageLookup.none)
        commonSense.sync.linkPage(itemId: "m1", pageUrl: "commonsensemedia.org/movie-reviews/heat")
        var last = before
        while let next = await lookups.next() {
            last = next
            if next != .reading { break }
        }
        XCTAssertEqual(last, .read)
        XCTAssertEqual(api.startedPages, [[page]])
    }

    func testOnlyTheOwnerStartsAndLinks() async throws {
        let commonSense = session(childGraph(), store: try await catalog([heat]))
        commonSense.sync.start()
        commonSense.sync.linkPage(itemId: "m1", pageUrl: page)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(repository.asked("all"), 0)
        XCTAssertTrue(api.startedPages.isEmpty)
    }

    func testOnlyTheOwnerSetsAges() async throws {
        let store = try await catalog([heat])
        let parent = session(ownerGraph(), store: store).ratings
        let child = session(childGraph(), store: store).ratings
        try await child.setOwnAge(itemId: "m1", age: 3)
        let first = await current(child.ownAge(itemId: "m1"))
        XCTAssertEqual(first, .some(nil))
        try await parent.setOwnAge(itemId: "m1", age: 13)
        try await child.setOwnAge(itemId: "m1", age: nil)
        let kept = await current(parent.ownAge(itemId: "m1"))
        XCTAssertEqual(kept, .some(13))
    }

    func testRatingsAreTheSavedLibrary() async throws {
        let store = try await catalog([
            heat, catalogItem("m2", "Arrietty", year: 2010), catalogItem("m3", "Zed", year: nil),
        ])
        try await store.saveCommonSense(
            baseUrl: owner.baseUrl,
            found: ["m1": review("heat", title: "Heat", age: 16)],
            notFound: ["m2"],
        )
        let ratings = session(ownerGraph(), store: store).ratings
        let titles = await current(ratings.library()) ?? []
        XCTAssertEqual(titles.map(\.title), ["Arrietty", "Heat", "Zed"])
        XCTAssertEqual(titles.map(\.state), [.notFound, .rated, .notLookedUp])
        XCTAssertEqual(titles[1].age, 16)
        XCTAssertEqual(titles[1].reviewUrl, page)
        let saved = await current(ratings.review(itemId: "m1"))
        XCTAssertEqual(saved??.ageRecommendation, 16)
    }

    private func current<Value>(_ stream: AsyncStream<Value>) async -> Value? {
        for await value in stream { return value }
        return nil
    }
}
