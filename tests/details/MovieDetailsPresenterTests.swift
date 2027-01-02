import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreStorageImpl
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeatureShellFakes
import IntegrationsCommonSenseApi
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureDetailsImpl

private let english = AudioTrack(id: "1", language: "eng")
private let japanese = AudioTrack(id: "2", language: "jpn", isDefault: true)
private let forced = SubtitleTrack(id: "3", language: "eng", isForced: true)
private let uhd = MediaVersion(
    id: "v4k",
    name: "4K",
    audio: [english, japanese],
    subtitles: [forced],
)
private let hd = MediaVersion(id: "v1080", name: "1080p", audio: [english])
private let movie = MediaItem(
    id: "m1",
    name: "Akira",
    year: 1988,
    type: .movie,
    libraryId: nil,
    versions: [uhd, hd],
)
private let similar = MediaItem(
    id: "m2",
    name: "Ghost in the Shell",
    year: 1995,
    type: .movie,
    libraryId: nil,
)
private let show = MediaItem(
    id: "s1",
    name: "Cowboy Bebop",
    year: 1998,
    type: .series,
    libraryId: nil,
)
private let special = MediaItem(
    id: "e0",
    name: "Session XX",
    year: nil,
    type: .episode,
    libraryId: nil,
    seasonNumber: 0,
    episodeNumber: 1,
)
private let pilot = MediaItem(
    id: "e1",
    name: "Asteroid Blues",
    year: nil,
    type: .episode,
    libraryId: nil,
    seasonNumber: 1,
    episodeNumber: 1,
)

/// The movie, stopped at 50 of its 100 minutes, with a chapter before there and one near the end.
private var partWay: MediaItem {
    var item = movie
    item.runtime = .seconds(100 * 60)
    item.userData = UserData(resumePosition: .seconds(50 * 60))
    item.chapters = [
        Chapter(start: .seconds(10 * 60), name: "Start"),
        Chapter(start: .seconds(97 * 60), name: "End"),
    ]
    return item
}

@MainActor
final class MovieDetailsPresenterTests: XCTestCase {
    private let repository = DetailsRepository()
    private let links = FakeLinks()
    private var database: StorageDatabase!
    private var catalog: (any CatalogStore)!

    override func setUp() async throws {
        database = try StorageDatabase.inMemory()
        catalog = SqlCatalogStore(storageDatabase: database)
        repository.titles["m1"] = .content(movie)
        repository.similarAnswer = .content([similar])
        repository.extrasAnswer = .content([Extra(id: "t", name: "Trailer", kind: .trailer)])
    }

    private func open(
        _ itemId: String = "m1",
        graph: SessionGraph = ownerGraph(),
        clock: FakeWatchClock = FakeWatchClock(),
        commonSense: FakeCommonSense = FakeCommonSense(),
    ) -> PresenterTester<MovieDetailsPresenter> {
        let signInManager = FakeSignInManager(graph)
        let providers = DetailsProviders(repository: repository, clock: clock)
        let catalog: any CatalogStore = catalog
        let links = links
        return PresenterTester {
            MovieDetailsPresenter(
                arguments: DetailsArguments(itemId: itemId, links: links),
                signInManager: signInManager,
                libraryProviders: providers,
                catalogStore: catalog,
                commonSenseProviders: commonSense,
            )
        }
    }

    @discardableResult
    private func loaded(_ screen: PresenterTester<MovieDetailsPresenter>) async throws
        -> MovieDetailsState
    {
        try await screen.state { $0.itemInfo != nil && !$0.filling }
    }

    private func labels(_ state: MovieDetailsState) -> [String] {
        state.actions.buttons.map(\.label)
    }

    private func push(_ player: TitlePlayer) -> RecordingNavigator.Call { .push(AnyNavKey(player)) }

    private func stills(_ state: MovieDetailsState, _ shelf: DetailsShelf) -> [StillCardItem] {
        if case .stills(let stills) = state[shelf] { stills } else { [] }
    }

    func testStartLoadsTheMovieAndPicksDefaults() async throws {
        let screen = open()
        if case .none = screen.current.loadingMessage { XCTFail("not loading") }
        let state = try await loaded(screen)
        XCTAssertEqual(state.itemInfo?.title, "Akira")
        XCTAssertNil(state.loadingMessage)
        // First version; its default audio (Japanese) and its forced subtitles.
        XCTAssertEqual(state.playback.version?.selectedId, "v4k")
        XCTAssertEqual(state.playback.audio?.selectedId, "2")
        XCTAssertEqual(state.playback.subtitles?.selectedId, "3")
        XCTAssertEqual(state[.moreLikeThis], .titles([shelfCardOf(similar)]))
        // A trailer extra means the Trailer button shows.
        XCTAssertEqual(
            labels(state),
            ["Play", "Restart", "Trailer", "Mark watched", "Add to favourites", "Media info"],
        )
    }

    func testThePageShowsWithTheItemAndTheRestFillsIn() async throws {
        repository.hold("extras", "similar")
        let screen = open()
        let early = try await screen.state { $0.itemInfo != nil }
        XCTAssertTrue(early.filling)
        XCTAssertNil(early.loadingMessage)
        XCTAssertNil(early[.moreLikeThis])
        XCTAssertEqual(
            labels(early),
            ["Play", "Restart", "Mark watched", "Add to favourites", "Media info"],
        )
        repository.release("similar")
        let some = try await screen.state { $0[.moreLikeThis] != nil }
        XCTAssertTrue(some.filling)
        repository.release("extras")
        let all = try await screen.state { !$0.filling }
        XCTAssertEqual(
            labels(all),
            ["Play", "Restart", "Trailer", "Mark watched", "Add to favourites", "Media info"],
        )
        XCTAssertEqual(all[.moreLikeThis], .titles([shelfCardOf(similar)]))
    }

    func testAShowsShelvesWaitForItsEpisodes() async throws {
        repository.titles["s1"] = .content(show)
        repository.episodesAnswer = .content([special, pilot])
        repository.extrasAnswer = .content([])
        repository.hold("episodes")
        let screen = open("s1")
        let early = try await screen.state { $0.itemInfo != nil }
        XCTAssertTrue(early.episodesLoading)
        XCTAssertEqual(early.shelves, [])
        XCTAssertEqual(early.actions.buttons.first?.action, .play)
        screen.send(.buttonClicked(.play))
        XCTAssertEqual(screen.navigator.calls, [])
        repository.release("episodes")
        let all = try await screen.state { !$0.filling }
        XCTAssertFalse(all.episodesLoading)
        XCTAssertEqual(all.shelves.first?.shelf, .episodes)
        XCTAssertEqual(labels(all).first, "Play S1 · E1")
    }

    func testAPageLeftBeforeAllOfItCameIsFilledWhenShownAgain() async throws {
        repository.hold("similar")
        let screen = open()
        try await screen.state { $0.itemInfo != nil }
        screen.cover()
        try await screen.settle()
        repository.release("similar")
        screen.show()
        let state = try await screen.state { !$0.filling }
        XCTAssertEqual(state[.moreLikeThis], .titles([shelfCardOf(similar)]))
    }

    func testAFailedLoadSaysWhyAndRetries() async throws {
        repository.titles["m1"] = .error(.timeout())
        let screen = open()
        let failed = try await screen.state { $0.error != nil }
        XCTAssertEqual(failed.error, ApiError.timeout().message)
        XCTAssertNil(failed.loadingMessage)
        repository.titles["m1"] = .content(movie)
        screen.send(.retryClicked)
        let state = try await loaded(screen)
        XCTAssertNil(state.error)
    }

    func testPickingAVersionResetsItsTracksAndIsRemembered() async throws {
        let screen = open()
        try await loaded(screen)
        screen.send(.optionPicked(.version, id: "v1080"))
        let state = try await screen.state { $0.playback.version?.selectedId == "v1080" }
        XCTAssertEqual(state.playback.audio?.selectedId, "1")
        XCTAssertNil(state.playback.subtitles?.selectedId)
        try await screen.settle(until: { repository.saved("m1")?.versionId == "v1080" })
        XCTAssertEqual(repository.saved("m1")?.versionId, "v1080")
        screen.send(.buttonClicked(.play))
        XCTAssertEqual(
            screen.navigator.calls,
            [
                push(
                    TitlePlayer(
                        itemId: "m1",
                        startMs: 0,
                        versionId: "v1080",
                        audioId: "1",
                        fromDetails: true,
                    )
                )
            ],
        )
    }

    func testAudioAndSubtitlePicksAreKeptAndSubtitlesCanBeOff() async throws {
        let screen = open()
        try await loaded(screen)
        screen.send(.optionPicked(.audio, id: "1"))
        screen.send(.optionPicked(.subtitles, id: nil))
        try await screen.state {
            $0.playback.audio?.selectedId == "1" && $0.playback.subtitles?.selectedId == nil
        }
        try await screen.settle(until: { repository.saved("m1")?.audioLanguage == "eng" })
        XCTAssertEqual(repository.saved("m1")?.audioLanguage, "eng")
        screen.send(.buttonClicked(.play))
        XCTAssertEqual(
            screen.navigator.calls,
            [
                push(
                    TitlePlayer(
                        itemId: "m1",
                        startMs: 0,
                        versionId: "v4k",
                        audioId: "1",
                        fromDetails: true,
                    )
                )
            ],
        )
    }

    func testFavouritesHideWhenTheServerHasNone() async throws {
        repository.favoriteAnswer = .error(.notSupported(what: "keep favourites"))
        let screen = open()
        try await loaded(screen)
        screen.send(.buttonClicked(.favorite))
        let state = try await screen.state {
            !$0.actions.buttons.contains { $0.action == .favorite }
        }
        XCTAssertNil(state.actions.notice)
    }

    func testFavouriteAndWatchedFlipAtOnce() async throws {
        let screen = open()
        try await loaded(screen)
        screen.send(.buttonClicked(.favorite))
        screen.send(.buttonClicked(.watched))
        let state = try await screen.state { $0.actions.buttons.filter(\.on).count == 2 }
        XCTAssertEqual(
            labels(state),
            ["Play", "Restart", "Trailer", "Watched", "Favourite", "Media info"],
        )
        try await screen.settle(until: {
            repository.asked("setFavorite m1 true") == 1
                && repository.asked("setPlayed m1 true") == 1
        })
        XCTAssertEqual(repository.asked("setFavorite m1 true"), 1)
        XCTAssertEqual(repository.asked("setPlayed m1 true"), 1)
    }

    func testARefusedWatchedMarkGoesBackAndSaysSo() async throws {
        repository.playedAnswer = .error(.timeout())
        let screen = open()
        try await loaded(screen)
        screen.send(.buttonClicked(.watched))
        let state = try await screen.state { $0.actions.notice != nil }
        XCTAssertEqual(state.actions.notice, "Couldn't mark as watched")
        XCTAssertTrue(labels(state).contains("Mark watched"))
    }

    func testAShowListsItsEpisodesAndPlaysTheFirst() async throws {
        repository.titles["s1"] = .content(show)
        repository.episodesAnswer = .content([special, pilot])
        repository.extrasAnswer = .content([])
        let screen = open("s1")
        let state = try await loaded(screen)
        XCTAssertEqual(stills(state, .episodes).map(\.title), ["Session XX", "Asteroid Blues"])
        XCTAssertEqual(stills(state, .episodes).map(\.subtitle), ["Special", "S1 · E1"])
        // The first shelf; no chapters, Restart, Trailer or Media info for a show.
        XCTAssertEqual(state.shelves.first?.shelf, .episodes)
        XCTAssertEqual(labels(state), ["Play S1 · E1", "Mark watched", "Add to favourites"])
        XCTAssertFalse(state.playback.hasPick)
        screen.send(.buttonClicked(.play))
        screen.send(.cardClicked(.episodes, index: 0, id: "e0"))
        XCTAssertEqual(
            screen.navigator.calls,
            [
                push(TitlePlayer(itemId: "e1", startMs: 0, fromDetails: true)),
                push(TitlePlayer(itemId: "e0", startMs: 0, fromDetails: true)),
            ],
        )
    }

    func testAnEpisodesOwnPageResumesAndPlaysFromTheStart() async throws {
        var episode = pilot
        episode.userData = UserData(resumePosition: .seconds(42 * 60 + 10))
        repository.titles["e1"] = .content(episode)
        let screen = open("e1")
        let state = try await loaded(screen)
        XCTAssertEqual(labels(state).prefix(2), ["Resume from 42:10", "Restart"])
        screen.send(.buttonClicked(.play))
        screen.send(.buttonClicked(.restart))
        XCTAssertEqual(
            screen.navigator.calls,
            [
                push(TitlePlayer(itemId: "e1", startMs: 2_530_000, fromDetails: true)),
                push(TitlePlayer(itemId: "e1", startMs: 0, fromDetails: true)),
            ],
        )
    }

    func testTheHeaderAndShelvesOfAFullMovie() async throws {
        var item = partWay
        item.officialRating = "R"
        item.genres = ["Animation", "Action"]
        item.overview = "Neo-Tokyo."
        item.tagline = " "
        item.people = [
            Person(id: "p", name: "A Director", kind: .director),
            Person(id: "q", name: "An Actor", kind: .actor, role: "Kaneda"),
            Person(id: "q", name: "An Actor", kind: .actor, role: "Kaneda"),
        ]
        repository.titles["m1"] = .content(item)
        repository.extrasAnswer = .content([
            Extra(id: "x", name: "Making of", kind: .featurette, runtime: .seconds(250))
        ])
        let state = try await loaded(open())
        XCTAssertEqual(state.itemInfo?.facts, "1988 · 1h 40m · Animation, Action")
        XCTAssertEqual(state.itemInfo?.badges, [.ageRating("R")])
        XCTAssertNil(state.itemInfo?.tagline)
        XCTAssertEqual(
            state.shelves.map(\.shelf),
            [.castAndCrew, .chapters, .extras, .moreLikeThis],
        )
        if case .people(let people) = state[.castAndCrew] {
            XCTAssertEqual(people.map(\.role), ["Director", "Kaneda"])
        } else {
            XCTFail("no cast")
        }
        XCTAssertEqual(stills(state, .chapters).map(\.subtitle), ["10:00", "1:37:00"])
        XCTAssertEqual(stills(state, .extras).map(\.subtitle), ["Featurette · 4:10"])
    }

    func testTrailersPlayHereOrOpenElsewhere() async throws {
        var item = movie
        item.remoteTrailers = [RemoteTrailer(url: "https://video.example/watch")]
        repository.titles["m1"] = .content(item)
        repository.extrasAnswer = .content([])
        let screen = open()
        try await loaded(screen)
        screen.send(.buttonClicked(.trailer))
        try await screen.state { $0.actions.notice == "No app here can play the trailer" }
        XCTAssertEqual(links.asked, ["https://video.example/watch"])
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testSimilarTitlesOpenTheirOwnPage() async throws {
        let screen = open()
        try await loaded(screen)
        screen.send(.itemClicked("m2"))
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(TitleDetails(itemId: "m2")))])
    }

    func testComingBackKeepsThePageAndRefreshesWhereItStopped() async throws {
        let screen = open()
        try await loaded(screen)
        screen.send(.overviewClicked)
        try await screen.state { $0.sheet == .overview }
        // The player, over it, watched the first half hour.
        screen.cover()
        var watched = movie
        watched.userData = UserData(resumePosition: .seconds(30 * 60))
        repository.titles["m1"] = .content(watched)
        try await screen.settle()
        screen.show()
        let state = try await screen.state {
            $0.actions.buttons.first?.label == "Resume from 30:00"
        }
        XCTAssertEqual(state.sheet, .overview)
    }

    func testWithoutAReviewTheBadgeLinksItsPageByHand() async throws {
        let commonSense = FakeCommonSense()
        let screen = open(commonSense: commonSense)
        try await loaded(screen)
        screen.send(.commonSenseClicked)
        try await screen.state {
            $0.sheet
                == .linkPage(
                    address: "https://www.commonsensemedia.org/movie-reviews/akira",
                    notice: nil,
                )
        }
        screen.send(.linkAddressChanged("nope"))
        screen.send(.linkLookUpClicked)
        try await screen.state {
            if case .linkPage(_, let notice) = $0.sheet {
                notice?.hasPrefix("That isn't") == true
            } else {
                false
            }
        }
        screen.send(.linkAddressChanged("commonsensemedia.org/movie-reviews/akira/"))
        screen.send(.linkLookUpClicked)
        try await screen.state {
            if case .linkPage(_, let notice) = $0.sheet {
                notice?.hasPrefix("Looking it up") == true
            } else {
                false
            }
        }
        XCTAssertEqual(commonSense.sync.pages, ["commonsensemedia.org/movie-reviews/akira/"])
        screen.send(.sheetClosed)
        try await screen.state { $0.sheet == nil }
    }

    func testASavedReviewAndYourOwnAgeShow() async throws {
        let graph = ownerGraph()
        let review = CommonSenseReview(
            url: "https://www.commonsensemedia.org/movie-reviews/akira",
            title: "Akira",
            year: 1988,
            mediaType: nil,
            ageRecommendation: 16,
            officialRating: "R",
            overallRating: 4,
            parentsSay: nil,
            kidsSay: nil,
            verdict: "Intense.",
            contentAreas: [],
        )
        try await catalog.saveCommonSense(
            baseUrl: graph.active.baseUrl,
            found: ["m1": review],
            notFound: [],
        )
        try await catalog.setOwnAge(baseUrl: graph.active.baseUrl, itemId: "m1", age: 12)
        let screen = open(graph: graph)
        try await screen.state { $0.itemInfo != nil && $0.commonSense != nil && $0.ownAge == 12 }
        screen.send(.commonSenseClicked)
        try await screen.state { $0.sheet == .commonSense(review) }
    }

    func testASubAccountCantLinkAReview() async throws {
        let screen = open(graph: childGraph(look: .full))
        let state = try await loaded(screen)
        XCTAssertFalse(state.canLinkReview)
        screen.send(.commonSenseClicked)
        try await screen.settle()
        XCTAssertNil(screen.current.sheet)
    }

    func testWhatDoesntFitTheTimeLeftSaysSoAndDoesntPlay() async throws {
        var long = movie
        long.runtime = .seconds(96 * 60)
        repository.titles["m1"] = .content(long)
        let screen = open(clock: FakeWatchClock(left: .seconds(30 * 60)))
        try await loaded(screen)
        screen.send(.buttonClicked(.play))
        try await screen.state { $0.actions.notice == "Needs 96 min, only 30 min left" }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testStartingOverIsRefusedWhenLowOnTimeOrOutOfIt() async throws {
        repository.titles["m1"] = .content(partWay)
        let clock = FakeWatchClock(left: .seconds(4 * 60))
        let screen = open(clock: clock)
        try await loaded(screen)
        screen.send(.buttonClicked(.restart))
        try await screen.state { $0.actions.notice == "Rewind is off: less than 5 minutes left" }
        clock.state.value = .ended(.noTimeLeft)
        try await screen.state { $0.timeUp == .noTimeLeft }
        screen.send(.buttonClicked(.restart))
        try await screen.state { $0.actions.notice == "Rewind is off: time's up" }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testStartingOverPlaysWithPlentyOfTimeAndWithoutALimit() async throws {
        repository.titles["m1"] = .content(partWay)
        for clock in [FakeWatchClock(left: .seconds(180 * 60)), FakeWatchClock()] {
            let screen = open(clock: clock)
            try await loaded(screen)
            screen.send(.buttonClicked(.restart))
            XCTAssertNil(screen.current.actions.notice)
            XCTAssertEqual(screen.navigator.calls.count, 1)
        }
    }

    func testLowOnTimeAChapterBeforeTheResumePointIsRefusedAndALaterOnePlays() async throws {
        repository.titles["m1"] = .content(partWay)
        let screen = open(clock: FakeWatchClock(left: .seconds(4 * 60)))
        try await loaded(screen)
        screen.send(.cardClicked(.chapters, index: 0, id: "chapter-0"))
        try await screen.state { $0.actions.notice == "Rewind is off: less than 5 minutes left" }
        XCTAssertEqual(screen.navigator.calls, [])
        screen.send(.cardClicked(.chapters, index: 1, id: "chapter-1"))
        try await screen.state { $0.actions.notice == nil }
        XCTAssertEqual(screen.navigator.calls.count, 1)
    }
}
