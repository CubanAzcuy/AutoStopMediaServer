import CoreStorageApi
import IntegrationsCommonSenseApi
import SwiftMultiplatformHttp
import XCTest

@testable import IntegrationsCommonSenseImpl

private let heat = catalogItem("m1", "Heat", year: 1995)
private let arrietty = catalogItem("m2", "Arrietty", year: 2010)
private let heatReview = review("heat", title: "Heat", year: 1995, age: 16)
private let arriettyReview = review(
    "the-secret-world-of-arrietty",
    title: "The Secret World of Arrietty",
    year: 2012,
    age: 6,
)
private let heatFound = CommonSenseMatch(query: "Heat", review: heatReview)
private let arriettyFound = CommonSenseMatch(query: arriettyReview.url, review: arriettyReview)

private func finished(_ matches: [CommonSenseMatch]) -> LookupProgress {
    LookupProgress(matches: matches, state: .finished)
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    var all: [String] { lock.withLock { values } }
    func add(_ value: String) { lock.withLock { values.append(value) } }
}

final class WorkerTests: XCTestCase {
    private let api = FakeCommonSenseApi()
    private let runs = InMemoryCommonSenseRunStore()
    private let model = FakeLanguageModel(
        reply: "https://www.commonsensemedia.org/movie-reviews/the-secret-world-of-arrietty"
    )

    private func worker(_ store: any CatalogStore, checkEvery: Duration = .milliseconds(1))
        -> CommonSenseWorker
    {
        CommonSenseWorker(
            catalog: store,
            commonSense: api,
            model: model,
            runStore: runs,
            checkEvery: checkEvery,
            retryAfter: .milliseconds(1),
        )
    }

    private func ratings(_ store: any CatalogStore) async -> [String: CatalogRating] {
        for await saved in store.observeRatings(owner: owner) {
            return Dictionary(uniqueKeysWithValues: saved.map { ($0.item.itemId, $0) })
        }
        return [:]
    }

    func testSearchesByTitleThenReadsCandidatePagesForTheMissed() async throws {
        let store = try await catalog([heat, arrietty, catalogItem("m3", "Nowhere", year: 2000)])
        api.titleAnswers = [
            LookupProgress(matches: [], state: .running),
            LookupProgress(matches: [heatFound], state: .running),
            finished([heatFound]),
        ]
        api.pageAnswers = [finished([arriettyFound])]
        let seen = Seen()
        let result = try await worker(store)
            .sync(owner: owner) { rated, total in seen.add("\(rated)/\(total)") }
        XCTAssertEqual(result, SyncResult(rated: 2, total: 3))
        XCTAssertEqual(api.started.map { Set($0) }, [["Heat", "Arrietty", "Nowhere"]])
        XCTAssertEqual(api.startedPages.count, 1)
        XCTAssertTrue(
            api.startedPages[0].contains("https://www.commonsensemedia.org/movie-reviews/nowhere-1")
        )
        XCTAssertEqual(api.startedPages[0].count, Set(api.startedPages[0]).count)
        XCTAssertEqual(seen.all.last, "2/3")
        let saved = await ratings(store)
        XCTAssertEqual(saved["m1"]?.commonSenseAge, 16)
        XCTAssertEqual(saved["m2"]?.commonSenseAge, 6)
        XCTAssertEqual(saved["m3"]?.lookedUp, true)
        XCTAssertNil(saved["m3"]?.reviewUrl)
        let candidates = try await store.candidates(baseUrl: owner.baseUrl)
        XCTAssertTrue(candidates.isEmpty)
        let unfinished = await worker(store).hasUnfinishedSync(owner: owner)
        XCTAssertFalse(unfinished)
    }

    func testAllInStopsTheRunAndChecksOnceMore() async throws {
        let store = try await catalog([heat])
        api.titleAnswers = [LookupProgress(matches: [heatFound], state: .running)]
        let result = try await worker(store).sync(owner: owner)
        XCTAssertEqual(result, SyncResult(rated: 1, total: 1))
        XCTAssertEqual(api.stopped, ["titles"])
        XCTAssertEqual(api.checks, 2)
        XCTAssertTrue(api.startedPages.isEmpty)
    }

    func testNothingToLookUpStartsNothing() async throws {
        let store = try await catalog([])
        let result = try await worker(store).sync(owner: owner)
        XCTAssertEqual(result, SyncResult(rated: 0, total: 0))
        XCTAssertTrue(api.started.isEmpty)
    }

    func testARunThatEndsEarlyMarksNothing() async throws {
        let store = try await catalog([heat, arrietty])
        api.titleAnswers = [LookupProgress(matches: [heatFound], state: .endedEarly)]
        do {
            _ = try await worker(store).sync(owner: owner)
            XCTFail("no error")
        } catch {
            XCTAssertEqual(
                String(describing: error),
                "the lookup ended early; sync again for the rest",
            )
        }
        let waiting = try await store.notLookedUp(owner: owner)
        XCTAssertEqual(waiting.map(\.itemId), ["m2"])
        let unfinished = await worker(store).hasUnfinishedSync(owner: owner)
        XCTAssertFalse(unfinished)
    }

    func testAFailingCallIsTriedFiveTimes() async throws {
        let store = try await catalog([heat])
        api.titleAnswers = [finished([heatFound])]
        api.failures = 4
        let result = try await worker(store).sync(owner: owner)
        XCTAssertEqual(result.rated, 1)

        let other = try await catalog([arrietty])
        api.failures = 5
        do {
            _ = try await worker(other).sync(owner: owner)
            XCTFail("no error")
        } catch {
            XCTAssertEqual(
                error as? CommonSenseSyncError,
                CommonSenseSyncError(description: "no network"),
            )
        }
        XCTAssertEqual(api.failures, 0)
    }

    func testARunIsKeptWhenTheNetworkIsTheTrouble() async throws {
        let store = try await catalog([heat])
        let lookup = LookupRun(
            lookup: CommonSenseLookup(id: "titles", resultsId: "titles-data"),
            asked: 1,
        )
        await StartedRuns(store: runs)
            .save(
                SavedSync(stage: .titles(lookup), rated: 0, total: 1),
                work: CommonSenseWorker.uniqueName(owner),
            )
        api.failure = HttpError.timeout
        api.failures = 5
        do {
            _ = try await worker(store).sync(owner: owner)
            XCTFail("no error")
        } catch {
            XCTAssertTrue(error is CommonSenseSyncError)
        }
        api.titleAnswers = [finished([heatFound])]
        let result = try await worker(store).sync(owner: owner)
        XCTAssertEqual(result, SyncResult(rated: 1, total: 1))
        XCTAssertTrue(api.started.isEmpty)
    }

    func testACutOffSyncCarriesOnWithItsRun() async throws {
        let store = try await catalog([heat])
        let slow = worker(store, checkEvery: .seconds(30))
        let cut = Task { try await slow.sync(owner: owner) }
        let noted = try await waitFor { await slow.hasUnfinishedSync(owner: owner) }
        XCTAssertTrue(noted)
        cut.cancel()
        do {
            _ = try await cut.value
            XCTFail("not cancelled")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        api.titleAnswers = [finished([heatFound])]
        let result = try await worker(store).sync(owner: owner)
        XCTAssertEqual(result, SyncResult(rated: 1, total: 1))
        XCTAssertEqual(api.started.count, 1)
    }

    func testAPageByHandIsTakenWhateverItsYear() async throws {
        let store = try await catalog([heat])
        let page = "https://www.commonsensemedia.org/movie-reviews/heat-1986"
        api.pageAnswers = [
            LookupProgress(
                matches: [
                    CommonSenseMatch(
                        query: page,
                        review: review("heat-1986", title: "Heat", year: 1986, age: 15),
                    )
                ],
                state: .running,
            )
        ]
        try await worker(store).readPage(owner: owner, itemId: "m1", pageUrl: page)
        let saved = await ratings(store)
        XCTAssertEqual(saved["m1"]?.commonSenseAge, 15)
        XCTAssertEqual(api.stopped, ["pages"])
    }

    func testAPageThatIsNoReviewSaysSoAfterOneMoreCheck() async throws {
        let store = try await catalog([heat])
        api.pageAnswers = [finished([])]
        do {
            try await worker(store)
                .readPage(
                    owner: owner,
                    itemId: "m1",
                    pageUrl: "https://www.commonsensemedia.org/movie-reviews/none",
                )
            XCTFail("no error")
        } catch {
            XCTAssertEqual(
                String(describing: error),
                "that address isn't a Common Sense review page",
            )
        }
        XCTAssertEqual(api.checks, 2)
    }

    /// The Kotlin app's "a saved run is reused only for the same titles": here a sync always
    /// carries on its own, and a page read is reused only for the same address.
    func testASavedPageRunIsReusedOnlyForTheSameAddress() async throws {
        let store = try await catalog([heat])
        let page = "https://www.commonsensemedia.org/movie-reviews/heat"
        let saved = SavedPage(
            address: page,
            run: LookupRun(
                lookup: CommonSenseLookup(id: "pages", resultsId: "pages-data"),
                asked: 1,
            ),
        )
        await StartedRuns(store: runs)
            .save(saved, work: CommonSenseWorker.pageWorkName(owner, itemId: "m1"))
        api.pageAnswers = [finished([CommonSenseMatch(query: page, review: heatReview)])]
        try await worker(store).readPage(owner: owner, itemId: "m1", pageUrl: page)
        XCTAssertTrue(api.startedPages.isEmpty)

        await StartedRuns(store: runs)
            .save(saved, work: CommonSenseWorker.pageWorkName(owner, itemId: "m1"))
        try await worker(store).readPage(owner: owner, itemId: "m1", pageUrl: page + "-0")
        XCTAssertEqual(api.startedPages, [[page + "-0"]])
    }

    func testRecordsAreKeptInAPreferencesFile() async throws {
        let folder = NSTemporaryDirectory() + "commonsense-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let store = PreferencesCommonSenseRunStore(path: folder + "/runs")
        try await store.setRecord("one", work: "sync")
        let kept = await store.record(work: "sync")
        XCTAssertEqual(kept, "one")
        try await store.setRecord(nil, work: "sync")
        let gone = await store.record(work: "sync")
        XCTAssertNil(gone)
    }
}
