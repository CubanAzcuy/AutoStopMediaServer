import CoreNavigation
import CoreStorageImpl
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureDetailsImpl

private let version = MediaVersion(
    id: "v1",
    name: "1080p",
    audio: [
        AudioTrack(id: "1", language: "eng", isDefault: true),
        AudioTrack(id: "2", language: "jpn"),
    ],
)
private let bluey = MediaItem(id: "s1", name: "Bluey", year: 2018, type: .series, libraryId: nil)
private let first = MediaItem(
    id: "e1",
    name: "Magic Xylophone",
    year: 2018,
    type: .episode,
    libraryId: nil,
    seasonNumber: 1,
    episodeNumber: 1,
    versions: [version],
    userData: UserData(played: true),
)
private let second = MediaItem(
    id: "e2",
    name: "Hospital",
    year: 2018,
    type: .episode,
    libraryId: nil,
    seasonNumber: 1,
    episodeNumber: 2,
    versions: [version],
)
private let film = MediaItem(
    id: "m1",
    name: "Up",
    year: 2009,
    type: .movie,
    libraryId: nil,
    runtime: .seconds(96 * 60),
)

@MainActor
final class TitleOverviewPresenterTests: XCTestCase {
    private let repository = DetailsRepository()

    private func open(_ itemId: String, clock: FakeWatchClock = FakeWatchClock()) throws
        -> PresenterTester<TitleOverviewPresenter>
    {
        let signInManager = FakeSignInManager(childGraph())
        let providers = DetailsProviders(repository: repository, clock: clock)
        let catalog = SqlCatalogStore(storageDatabase: try StorageDatabase.inMemory())
        return PresenterTester {
            TitleOverviewPresenter(
                arguments: DetailsArguments(itemId: itemId, links: FakeLinks()),
                signInManager: signInManager,
                libraryProviders: providers,
                catalogStore: catalog,
            )
        }
    }

    private func loaded(_ screen: PresenterTester<TitleOverviewPresenter>) async throws
        -> TitleOverviewState
    {
        try await screen.state { $0.info != nil }
    }

    func testAShowPlaysItsNextEpisodeWithTheAccountsPicks() async throws {
        repository.titles["s1"] = .content(bluey)
        repository.episodesAnswer = .content([first, second])
        repository.choices["e2"] = ItemChoice(
            versionId: "v1",
            audioId: "2",
            audioLanguage: "jpn",
            subtitleId: nil,
            subtitleLanguage: nil,
        )
        let screen = try open("s1")
        let state = try await loaded(screen)
        XCTAssertEqual(state.buttons.map(\.label), ["Play S1 · E2", "Add to favourites"])
        screen.send(.buttonClicked(.play))
        screen.send(.buttonClicked(.play))
        try await screen.settle(until: { !screen.navigator.calls.isEmpty })
        XCTAssertEqual(
            screen.navigator.calls,
            [
                .push(
                    AnyNavKey(
                        TitlePlayer(
                            itemId: "e2",
                            startMs: 0,
                            versionId: "v1",
                            audioId: "2",
                            fromDetails: true,
                        )
                    )
                )
            ],
        )
    }

    func testAFailedLoadRetries() async throws {
        repository.titles["m1"] = .error(.timeout())
        let screen = try open("m1")
        try await screen.state { $0.error == ApiError.timeout().message }
        repository.titles["m1"] = .content(film)
        screen.send(.retryClicked)
        try await screen.state { $0.info != nil && $0.error == nil }
    }

    func testFavouriteAndTheWholeDescription() async throws {
        repository.titles["m1"] = .content(film)
        let screen = try open("m1")
        _ = try await loaded(screen)
        screen.send(.buttonClicked(.favorite))
        try await screen.state { $0.buttons.contains { $0.label == "Favourite" } }
        screen.send(.overviewShown(open: true))
        try await screen.state { $0.overviewOpen }
    }

    func testWhatDoesntFitTheTimeLeftSaysSoAndDoesntPlay() async throws {
        repository.titles["m1"] = .content(film)
        let screen = try open("m1", clock: FakeWatchClock(left: .seconds(30 * 60)))
        _ = try await loaded(screen)
        try await screen.state { $0.timeNote == "Needs 96 min, only 30 min left" }
        screen.send(.buttonClicked(.play))
        try await screen.settle()
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testAnUnknownLengthCantPlayOnATimedAccount() async throws {
        var unknown = film
        unknown.runtime = nil
        repository.titles["m1"] = .content(unknown)
        let screen = try open("m1", clock: FakeWatchClock(left: .seconds(30 * 60)))
        try await screen.state { $0.timeNote == "Length unknown: can't play on a timed account" }
        screen.send(.buttonClicked(.play))
        try await screen.settle()
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testStartingOverIsRefusedWhenLowOnTime() async throws {
        var partWay = film
        partWay.userData = UserData(resumePosition: .seconds(50 * 60))
        repository.titles["m1"] = .content(partWay)
        let screen = try open("m1", clock: FakeWatchClock(left: .seconds(4 * 60)))
        let state = try await loaded(screen)
        XCTAssertEqual(
            state.buttons.map(\.label),
            ["Resume from 50:00", "Start over", "Add to favourites"],
        )
        screen.send(.buttonClicked(.restart))
        try await screen.state { $0.timeNote == "Rewind is off: less than 5 minutes left" }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testTheNextEpisodeComesAfterTheLastOneWatched() async throws {
        var skipped = first
        skipped.userData = UserData()
        var watched = second
        watched.userData = UserData(played: true)
        var third = second
        third.id = "e3"
        third.episodeNumber = 3
        repository.titles["s1"] = .content(bluey)
        repository.episodesAnswer = .content([skipped, watched, third])
        let state = try await loaded(try open("s1"))
        XCTAssertEqual(state.buttons.first?.label, "Play S1 · E3")
    }
}
