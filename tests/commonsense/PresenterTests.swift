import CoreStorageApi
import CoreUILogic
import FeatureShellFakes
import Foundation
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession
import XCTest

@testable import FeatureCommonSenseImpl

private let heat = RatedTitle(
    itemId: "m1",
    title: "Heat",
    year: 1995,
    isShow: false,
    state: .rated,
    age: 16,
    reviewUrl: "https://www.commonsensemedia.org/movie-reviews/heat",
)
private let arrietty = RatedTitle(
    itemId: "m2",
    title: "Arrietty",
    year: 2010,
    isShow: false,
    state: .notFound,
    age: nil,
    reviewUrl: nil,
)

private final class FakeSync: CommonSenseSync, @unchecked Sendable {
    private let lock = NSLock()
    private var startCount = 0
    private var pages: [String: String] = [:]
    let lookup = StateHolder(PageLookup.none)
    let state = StateHolder(SyncProgress.idle)
    var starts: Int { lock.withLock { startCount } }
    var linked: [String: String] { lock.withLock { pages } }

    var progress: SyncProgress { state.value }
    func observeProgress() -> AsyncStream<SyncProgress> { state.values }
    func start() { lock.withLock { startCount += 1 } }
    func resume() {}
    func linkPage(itemId: String, pageUrl: String) { lock.withLock { pages[itemId] = pageUrl } }
    func pageLookup(itemId: String) -> AsyncStream<PageLookup> { lookup.values }
}

private final class FakeRatings: CommonSenseRatings, @unchecked Sendable {
    let titles: StateHolder<[RatedTitle]>
    private let lock = NSLock()
    private var ages: [String: Int] = [:]
    var ownAges: [String: Int] { lock.withLock { ages } }

    init(_ titles: [RatedTitle]) { self.titles = StateHolder(titles) }

    func review(itemId: String) -> AsyncStream<CommonSenseReview?> {
        StateHolder(CommonSenseReview?.none).values
    }
    func library() -> AsyncStream<[RatedTitle]> { titles.values }
    func ownAge(itemId: String) -> AsyncStream<Int?> { StateHolder(Int?.none).values }

    func setOwnAge(itemId: String, age: Int?) async throws {
        lock.withLock { ages[itemId] = age }
        titles.update { titles in
            for index in titles.indices where titles[index].itemId == itemId {
                titles[index].ownAge = age
            }
        }
    }
}

private struct FakeProviders: CommonSenseProviders {
    let sync: FakeSync
    let ratings: FakeRatings
    func commonSense(for graph: SessionGraph) -> SessionCommonSense {
        SessionCommonSense(sync: sync, ratings: ratings)
    }
}

@MainActor
final class CommonSensePresenterTests: XCTestCase {
    private let sync = FakeSync()

    private func open(_ ratings: FakeRatings, graph: SessionGraph = ownerGraph())
        -> PresenterTester<CommonSensePresenter>
    {
        let providers = FakeProviders(sync: sync, ratings: ratings)
        let signInManager = FakeSignInManager(graph)
        return PresenterTester {
            CommonSensePresenter(signInManager: signInManager, commonSenseProviders: providers)
        }
    }

    func testListsTheMissingThenEveryTitleAndLinksAnyByHand() async throws {
        let screen = open(FakeRatings([arrietty, heat]))
        let listed = try await screen.state { !$0.loading }
        XCTAssertEqual(listed.couldNotFind.map(\.title), ["Arrietty"])
        XCTAssertEqual(listed.allTitles.map(\.title), ["Arrietty", "Heat"])
        XCTAssertEqual(listed.allTitles.last?.age, 16)

        screen.send(.syncClicked)
        // Re-linking a rated one starts from its current review.
        screen.send(.titleClicked("m1"))
        let sheet = try await screen.state { $0.titleSheet != nil }.titleSheet
        XCTAssertEqual(sheet?.summary, "Common Sense says 16+")
        screen.send(try XCTUnwrap(sheet?.actions.first { $0.label == "Change its review" }?.onOk))
        let link = try await screen.state { $0.linkSheet != nil }
        XCTAssertEqual(link.linkSheet?.address, heat.reviewUrl)

        screen.send(.addressChanged("not a review"))
        screen.send(.lookUpClicked)
        try await screen.state { $0.linkSheet?.notice != nil }
        screen.send(.addressChanged("https://www.commonsensemedia.org/movie-reviews/heat-1995"))
        screen.send(.lookUpClicked)
        try await screen.state { $0.linkSheet == nil }
        XCTAssertEqual(sync.starts, 1)
        XCTAssertEqual(
            sync.linked,
            ["m1": "https://www.commonsensemedia.org/movie-reviews/heat-1995"],
        )
    }

    func testAnAgeOfYourOwnWinsAndCanBeUndone() async throws {
        let ratings = FakeRatings([heat])
        let screen = open(ratings)
        try await screen.state { !$0.loading }
        screen.send(.titleClicked("m1"))
        screen.send(.setAgeClicked)
        let picking = try await screen.state { $0.agePicker != nil }
        XCTAssertEqual(picking.agePicker?.title, "Heat: your age")
        XCTAssertEqual(picking.agePicker?.ages, Array(2...18))
        screen.send(.agePicked(13))
        let set = try await screen.state {
            $0.notice == "Heat is set to 13+" && $0.allTitles.first?.isOwnAge == true
        }
        XCTAssertTrue(set.allTitles.first?.detail.contains("Set by you: 13+") == true)
        XCTAssertNil(set.agePicker)
        XCTAssertEqual(ratings.ownAges["m1"], 13)

        screen.send(.titleClicked("m1"))
        let sheet = try await screen.state { $0.titleSheet != nil }.titleSheet
        XCTAssertEqual(sheet?.summary, "Set by you to 13+ (Common Sense says 16+)")
        screen.send(
            try XCTUnwrap(sheet?.actions.first { $0.label == "Use Common Sense's age" }?.onOk)
        )
        try await screen.state { $0.notice == "Heat uses Common Sense's age again" }
        XCTAssertNil(ratings.ownAges["m1"])
    }

    func testSearchAndTheKindFilterNarrowTheListAndItsLetters() async throws {
        let bluey = RatedTitle(
            itemId: "s1",
            title: "Bluey",
            year: 2018,
            isShow: true,
            state: .rated,
            age: 2,
            reviewUrl: nil,
        )
        let amelie = RatedTitle(
            itemId: "m3",
            title: "Amélie",
            year: 2001,
            isShow: false,
            state: .notLookedUp,
            age: nil,
            reviewUrl: nil,
        )
        let screen = open(FakeRatings([amelie, arrietty, bluey, heat]))
        let listed = try await screen.state { !$0.loading }
        XCTAssertEqual(listed.letters["B"]?.index, 2)

        screen.send(.kindPicked(.shows))
        try await screen.state { $0.allTitles.map(\.title) == ["Bluey"] }
        screen.send(.kindPicked(.all))
        screen.send(.queryChanged("amelie"))
        try await screen.state { $0.allTitles.map(\.title) == ["Amélie"] }
    }

    func testAPageThatCannotBeReadSaysWhy() async throws {
        sync.lookup.value = .failed(reason: "an older one")
        let screen = open(FakeRatings([heat]))
        try await screen.state { !$0.loading }
        screen.send(.titleClicked("m1"))
        screen.send(.linkReviewClicked)
        screen.send(.addressChanged("commonsensemedia.org/movie-reviews/heat"))
        screen.send(.lookUpClicked)
        let looking = try await screen.state { $0.notice != nil }
        XCTAssertTrue(looking.notice?.hasPrefix("Looking up Heat") == true)
        try await screen.settle()
        XCTAssertEqual(screen.current.notice, looking.notice)

        sync.lookup.value = .reading
        try await screen.settle()
        sync.lookup.value = .failed(reason: "that address isn't a Common Sense review page")
        try await screen.state {
            $0.notice == "Couldn't read that page: that address isn't a Common Sense review page"
        }
    }

    func testTheSyncLineFollowsTheSync() async throws {
        let screen = open(FakeRatings([arrietty, heat]))
        try await screen.state {
            $0.syncDetail == "1 of 2 rated. Looks up every title not asked about yet"
        }
        sync.state.value = .running(rated: 0, total: 0)
        try await screen.state { $0.syncDetail == "Getting your library ready…" }
        sync.state.value = .running(rated: 3, total: 9)
        try await screen.state { $0.syncDetail == "Syncing in the background: 3 of 9 found so far" }
        sync.state.value = .done(rated: 3, total: 9)
        try await screen.state { $0.syncDetail == "1 of 2 rated. Last sync found 3 of 9" }
        sync.state.value = .failed(reason: "no network")
        try await screen.state { $0.syncDetail == "Stopped: no network. OK to try again" }
    }

    func testASubAccountChangesNothing() async throws {
        let ratings = FakeRatings([heat])
        let screen = open(ratings, graph: childGraph())
        try await screen.state { !$0.loading }
        screen.send(.syncClicked)
        screen.send(.titleClicked("m1"))
        screen.send(.setAgeClicked)
        screen.send(.agePicked(3))
        screen.send(.clearAgeClicked)
        screen.send(.titleClicked("m1"))
        screen.send(.linkReviewClicked)
        screen.send(.lookUpClicked)
        try await screen.settle()
        XCTAssertEqual(sync.starts, 0)
        XCTAssertTrue(ratings.ownAges.isEmpty)
        XCTAssertTrue(sync.linked.isEmpty)
    }

    func testBackGoesBack() async throws {
        let screen = open(FakeRatings([]))
        screen.send(.backPressed)
        XCTAssertEqual(screen.navigator.calls, [.back])
    }
}
