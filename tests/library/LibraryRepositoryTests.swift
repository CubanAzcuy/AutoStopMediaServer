import CoreStorageApi
import DataLibraryApi
import SdkApi
import SdkSession
import XCTest

@testable import DataLibraryImpl

private let dune = item("m1", "Dune")
private let bluey = item("s1", "Bluey", .series, rating: "TV-Y")
private let blueyEpisode = item("e1", "Magic Xylophone", .episode, series: "s1")
private let zootopia = item("m1", "Zootopia", rating: "PG")
private let wanted = item("m2", "Wanted", rating: "R")
private let homeVideo = item("m3", "Birthday")
private let gentle = item("m4", "Gentle", rating: "PG-13")

private let matrix = MediaItem(
    id: "m9",
    name: "The Matrix",
    year: 1999,
    type: .movie,
    libraryId: nil,
    runtime: minutes(136),
    externalIds: ExternalIds(tmdb: 603),
)
private let pilot = item("e9", "Pilot", .episode, series: "s9", season: 1, episode: 1)
private let thrones = MediaItem(
    id: "s9",
    name: "Thrones",
    year: 2011,
    type: .series,
    libraryId: nil,
    externalIds: ExternalIds(tvdb: 121361),
)

/// The parent's progress, as the server has it.
private var parentsDune: MediaItem {
    var title = dune
    title.userData.resumePosition = minutes(90)
    return title
}

final class LibraryRepositoryTests: XCTestCase {
    // MARK: - Age

    func testOnlyTitlesUpToTheAgeAndNeverUnratedOnes() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        let server = FakeLibraryApi()
        server.allAnswer = [bluey, zootopia, wanted, homeVideo, gentle]
        let library = setup.repository(server, as: childSession(maxAge: 10))

        // Zootopia: PG (10) but Common Sense says 12. Wanted: R, but set to 10 by hand. Gentle:
        // PG-13, Common Sense 7.
        let names = try await library.fetchAll(type: .movies).names()
        XCTAssertEqual(names, ["Bluey", "Wanted", "Gentle"])
    }

    func testAnAgeSetByHandWinsOverTheServersCeiling() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveHandSetCatalog(ownAge: 10)
        // The server, asked for up to PG-13, leaves the R film out of its lists and search.
        let server = FakeLibraryApi()
        server.allAnswer = [bluey, zootopia]
        server.searchAnswer = []
        server.detailsAnswer = wanted
        let library = setup.repository(server, as: childSession(maxAge: 10))

        let all = try await library.fetchAll(type: .movies).names()
        let found = try await library.search(query: "want").names()
        let other = try await library.search(query: "bluey").names()
        let opened = await library.details(itemId: "m2")

        XCTAssertEqual(all, ["Bluey", "Wanted", "Zootopia"])
        XCTAssertEqual(found, ["Wanted"])
        XCTAssertEqual(other, [])
        XCTAssertNotNil(opened.contentOrNil)
    }

    func testAnAgeSetByHandAboveTheLimitOrOnlyCommonSensesStaysHidden() async throws {
        for ownAge in [11, nil] {
            let setup = try await LibrarySetup()
            try await setup.saveHandSetCatalog(ownAge: ownAge)
            // Common Sense says 4: that doesn't count over the ceiling.
            try await setup.catalog.saveCommonSense(
                baseUrl: den,
                found: ["m2": review("m2", 4)],
                notFound: [],
            )
            let server = FakeLibraryApi()
            server.allAnswer = []
            server.searchAnswer = []
            server.detailsAnswer = wanted
            let library = setup.repository(server, as: childSession(maxAge: 10))

            let all = try await library.fetchAll(type: .movies).names()
            let found = try await library.search(query: "m2").names()
            XCTAssertEqual(all, [])
            XCTAssertEqual(found, [])
            XCTAssertEqual(server.detailsAsked, [])
            let opened = await library.details(itemId: "m2")
            XCTAssertNil(opened.contentOrNil)
        }
    }

    func testNothingExtraIsAskedForWhenNoAgeIsSetByHand() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveHandSetCatalog(ownAge: nil)
        let server = FakeLibraryApi()
        server.allAnswer = [bluey]
        server.searchAnswer = [bluey]
        let library = setup.repository(server, as: childSession(maxAge: 10))

        _ = await library.fetchAll(type: .movies)
        _ = await library.search(query: "m2")

        XCTAssertEqual(server.detailsAsked, [])
    }

    func testAnAgeSetAfterTheFirstReadIsSeen() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        try await setup.catalog.setOwnAge(baseUrl: den, itemId: "m2", age: nil)
        let server = FakeLibraryApi()
        server.allAnswer = [zootopia]
        let library = setup.repository(server, as: childSession(maxAge: 10))
        let before = try await library.fetchAll(type: .movies).names()
        XCTAssertEqual(before, [])

        try await setup.catalog.setOwnAge(baseUrl: den, itemId: "m1", age: 8)

        try await eventually("Zootopia shown") {
            try await library.fetchAll(type: .movies).names() == ["Zootopia"]
        }
    }

    func testNoAgeLimitKeepsEverything() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        let server = FakeLibraryApi()
        server.allAnswer = [bluey, zootopia, homeVideo]
        let names = try await setup.repository(server).fetchAll(type: .movies).names()
        XCTAssertEqual(names, ["Bluey", "Zootopia", "Birthday"])
    }

    func testAnEpisodeWithoutARatingTakesItsShows() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        let server = FakeLibraryApi()
        server.randomEpisodesAnswer = [blueyEpisode]

        let four = try await setup.repository(server, as: childSession(maxAge: 4))
            .randomEpisodes(count: 12).names()
        let three = try await setup.repository(server, as: childSession(maxAge: 3))
            .randomEpisodes(count: 12).names()

        XCTAssertEqual(four, ["Magic Xylophone"])
        XCTAssertEqual(three, [])
    }

    func testAShowsAgeSetByHandHidesItsEpisodes() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        try await setup.catalog.setOwnAge(baseUrl: den, itemId: "s1", age: 12)
        var rated = blueyEpisode
        rated.officialRating = "TV-Y"
        let server = FakeLibraryApi()
        server.episodesAnswer = [rated, blueyEpisode]

        let episodes = try await setup.repository(server, as: childSession(maxAge: 10))
            .episodes(seriesId: "s1").names()

        XCTAssertEqual(episodes, [])
    }

    func testATitleOverTheAgeCantBeOpenedOrPlayed() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        let server = FakeLibraryApi()
        server.detailsAnswer = zootopia
        server.streamsAnswer = [testStream]
        let library = setup.repository(server, as: childSession(maxAge: 10))

        let opened = await library.details(itemId: "m1")
        let streams = await library.possibleStreams(itemId: "m1", versionId: nil)
        let parents = await setup.repository(server).possibleStreams(itemId: "m1", versionId: nil)

        XCTAssertNil(opened.contentOrNil)
        XCTAssertNil(streams.contentOrNil)
        XCTAssertEqual(parents.contentOrNil, [testStream])
    }

    func testBonusVideosAreOnlyForAccountsWithoutAnAgeLimit() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.extrasAnswer = [Extra(id: "x1", name: "Trailer", kind: .trailer)]

        let child = await setup.repository(server, as: childSession(maxAge: 10))
            .extras(itemId: "m1")
        let parents = await setup.repository(server).extras(itemId: "m1")

        XCTAssertEqual(child.contentOrNil, [])
        XCTAssertEqual(parents.contentOrNil?.count, 1)
    }

    /// Every way the repository hands out titles, asked for a forbidden one.
    func testAnAgeLimitedAccountNeverGetsAForbiddenTitleFromAnyCall() async throws {
        let setup = try await LibrarySetup()
        try await setup.saveAgeCatalog()
        try await setup.catalog.setOwnAge(baseUrl: den, itemId: "m2", age: 18)
        let adultEpisode = item("e5", "Late", .episode, rating: "TV-MA", series: "s5")
        let forbidden = [zootopia, wanted, homeVideo, adultEpisode]
        let mixed = forbidden + [bluey, gentle]
        let server = FakeLibraryApi()
        server.homeAnswer = shelvesOf(
            (.continueWatching, mixed),
            (.latest, mixed),
            (.tv, [adultEpisode]),
            (.movies, forbidden),
        )
        server.allAnswer = mixed
        server.searchAnswer = mixed
        server.similarAnswer = mixed
        server.episodesAnswer = mixed
        server.randomAnswer = mixed
        server.randomEpisodesAnswer = mixed
        server.nextAnswer = adultEpisode
        server.previousAnswer = adultEpisode
        server.streamsAnswer = [testStream]
        server.extrasAnswer = [Extra(id: "x1", name: "Trailer", kind: .trailer)]
        server.detailsById = Dictionary(
            uniqueKeysWithValues: (forbidden + [bluey, gentle]).map { ($0.id, $0) }
        )
        // What the account has saved from before: all of it forbidden now.
        for title in forbidden {
            try await setup.items.setFavorite(account: childKey, itemId: title.id, favorite: true)
            try await setup.items.saveProgress(
                account: childKey,
                itemId: title.id,
                positionMs: 60_000,
                played: false,
            )
            try await setup.items.addWatch(account: childKey, itemId: title.id)
            try await setup.items.addWatch(account: childKey, itemId: title.id)
        }
        let library = setup.repository(server, as: childSession(maxAge: 10))

        var given: [MediaItem] = []
        for shelf in try await library.fetchHome().value() { given += shelf.items }
        given += try await library.fetchAll(type: .movies).value()
        given += try await library.fetchAll(type: .shows).value()
        given += try await library.favorites().value()
        given += try await library.randomItems(type: .movies, count: 20).value()
        given += try await library.randomEpisodes(count: 20).value()
        given += try await library.search(query: "m").value()
        given += try await library.similar(itemId: "s1").value()
        given += try await library.episodes(seriesId: "s1").value()
        given += [try await library.nextEpisode(episodeId: "e1").value()].compactMap { $0 }
        given += [try await library.previousEpisode(episodeId: "e1").value()].compactMap { $0 }
        given += try await library.rewatched(limit: 10)
        for title in forbidden {
            let opened = await library.details(itemId: title.id)
            let streams = await library.possibleStreams(itemId: title.id, versionId: nil)
            given += [opened.contentOrNil].compactMap { $0 }
            XCTAssertNil(streams.contentOrNil, title.name)
        }
        let extras = try await library.extras(itemId: "m1").value()

        XCTAssertEqual(Set(given.map(\.name)), ["Bluey", "Gentle"])
        XCTAssertEqual(extras, [])
    }

    func testNothingUnfilteredWhenTheSavedLibraryCantBeRead() async throws {
        let setup = try await LibrarySetup(catalogStore: BrokenCatalog())
        let server = FakeLibraryApi()
        server.homeAnswer = shelvesOf((.latest, [wanted]))
        server.allAnswer = [wanted]
        server.searchAnswer = [wanted]
        server.similarAnswer = [wanted]
        server.episodesAnswer = [wanted]
        server.randomAnswer = [wanted]
        server.randomEpisodesAnswer = [wanted]
        server.nextAnswer = wanted
        server.previousAnswer = wanted
        server.detailsAnswer = wanted
        server.streamsAnswer = [testStream]
        try await setup.items.setFavorite(account: childKey, itemId: "m2", favorite: true)
        let library = setup.repository(server, as: childSession(maxAge: 10))

        let answered: [Bool] = [
            await library.fetchHome().errorOrNil != nil,
            await library.fetchAll(type: .movies).errorOrNil != nil,
            await library.favorites().errorOrNil != nil,
            await library.randomItems(type: .movies, count: 3).errorOrNil != nil,
            await library.randomEpisodes(count: 3).errorOrNil != nil,
            await library.search(query: "w").errorOrNil != nil,
            await library.details(itemId: "m2").errorOrNil != nil,
            await library.similar(itemId: "m2").errorOrNil != nil,
            await library.episodes(seriesId: "s1").errorOrNil != nil,
            await library.nextEpisode(episodeId: "e1").errorOrNil != nil,
            await library.previousEpisode(episodeId: "e1").errorOrNil != nil,
            await library.possibleStreams(itemId: "m2", versionId: nil).errorOrNil != nil,
        ]

        XCTAssertEqual(answered, Array(repeating: true, count: 12))
    }

    // MARK: - Time

    func testATimedAccountOnlySeesWhatFits() async throws {
        let setup = try await LibrarySetup()
        let short = item("e1", "Short", .episode, runtime: minutes(22))
        let long = item("m1", "Long", runtime: minutes(95))
        let unknown = item("m2", "No length")
        let show = item("s1", "A show", .series)
        let server = FakeLibraryApi()
        server.allAnswer = [short, long, unknown, show]

        let names =
            try await setup.repository(
                server,
                as: childSession(maxAge: nil, allowance: minutes(30)),
            )
            .fetchAll(type: .movies).names()

        XCTAssertEqual(names, ["Short", "A show"])
    }

    func testALengthTheServerLeftOutIsTheSavedOneAndWhatIsLeftCounts() async throws {
        let setup = try await LibrarySetup()
        try await setup.catalog.saveLibrary(
            owner: owner,
            kind: .movie,
            items: [catalogItem("m2", nil, runtimeMs: 20 * 60_000)],
        )
        let halfSeen = item("m1", "Half seen", runtime: minutes(95))
        try await setup.items.saveProgress(
            account: childKey,
            itemId: "m1",
            positionMs: 80 * 60_000,
            played: false,
        )
        let server = FakeLibraryApi()
        server.allAnswer = [halfSeen, item("m2", "Saved length")]

        let names =
            try await setup.repository(
                server,
                as: childSession(maxAge: nil, allowance: minutes(30)),
            )
            .fetchAll(type: .movies).names()

        XCTAssertEqual(names, ["Half seen", "Saved length"])
    }

    func testTheNextEpisodeHasToFitTheTimeLeft() async throws {
        let setup = try await LibrarySetup()
        var long = blueyEpisode
        long.runtime = minutes(45)
        var short = blueyEpisode
        short.runtime = minutes(22)
        let server = FakeLibraryApi()
        let library = setup.repository(
            server,
            as: childSession(maxAge: nil, allowance: minutes(30)),
        )

        server.nextAnswer = long
        let tooLong = try await library.nextEpisode(episodeId: "e0").value()
        server.nextAnswer = short
        let fits = try await library.nextEpisode(episodeId: "e0").value()

        XCTAssertNil(tooLong)
        XCTAssertEqual(fits?.id, "e1")
    }

    func testThePreviousEpisodeHasToBeWithinTheAgeButNeedNotFit() async throws {
        let setup = try await LibrarySetup()
        var long = blueyEpisode
        long.runtime = minutes(45)
        long.officialRating = "TV-Y"
        var adult = blueyEpisode
        adult.officialRating = "TV-MA"
        let server = FakeLibraryApi()

        server.previousAnswer = long
        let timed = setup.repository(server, as: childSession(maxAge: 7, allowance: minutes(30)))
        let allowed = try await timed.previousEpisode(episodeId: "e2").value()
        server.previousAnswer = adult
        let tooOld = try await setup.repository(server, as: childSession(maxAge: 7))
            .previousEpisode(episodeId: "e2").value()

        XCTAssertEqual(allowed?.id, "e1")
        XCTAssertNil(tooOld)
    }

    func testRandomPicksAskForMoreWhileARuleDropsTitles() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.randomAnswer = [
            bluey, item("m7", "Seven", rating: "G"), item("m8", "Eight", rating: "G"),
        ]

        let limited = try await setup.repository(server, as: childSession(maxAge: 7))
            .randomItems(type: .movies, count: 2).names()
        _ = await setup.repository(server).randomItems(type: .movies, count: 2)

        XCTAssertEqual(limited, ["Bluey", "Seven"])
        XCTAssertEqual(server.randomCounts, [6, 2])
    }

    // MARK: - Links out of the app

    func testOnlyTheOwnerGetsRemoteTrailers() async throws {
        let setup = try await LibrarySetup()
        var withTrailer = dune
        withTrailer.remoteTrailers = [
            RemoteTrailer(url: "https://video.media.example/watch", name: "Trailer")
        ]
        let server = FakeLibraryApi()
        server.detailsAnswer = withTrailer
        server.allAnswer = [withTrailer]

        let parents = try await setup.repository(server).details(itemId: "m1").value()
        let child = setup.repository(server, as: childSession(maxAge: nil))
        let opened = try await child.details(itemId: "m1").value()
        let listed = try await child.fetchAll(type: .movies).value()

        XCTAssertEqual(parents.remoteTrailers.count, 1)
        XCTAssertEqual(opened.remoteTrailers, [])
        XCTAssertEqual(listed.map(\.remoteTrailers), [[]])
    }

    // MARK: - Favourites and picks

    func testFavouritesBelongToTheAccount() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.detailsAnswer = dune
        let parents = setup.repository(server)
        _ = await parents.setFavorite(itemId: "m1", favorite: true)
        let parentsOwn = try await parents.details(itemId: "m1").value()
        let parentsList = try await parents.favorites().names()

        let child = setup.repository(server, as: childSession(maxAge: nil))
        let childs = try await child.details(itemId: "m1").value()
        let childsList = try await child.favorites().names()

        XCTAssertTrue(parentsOwn.userData.isFavorite)
        XCTAssertEqual(parentsList, ["Dune"])
        XCTAssertFalse(childs.userData.isFavorite)
        XCTAssertEqual(childsList, [])
    }

    func testAPickIsRememberedForTheAccount() async throws {
        let setup = try await LibrarySetup()
        let choice = ItemChoice(
            versionId: "hd",
            audioId: "2",
            audioLanguage: "jpn",
            subtitleId: nil,
            subtitleLanguage: nil,
        )
        let parents = setup.repository(FakeLibraryApi())
        try await parents.saveChoice(itemId: "m1", choice: choice)

        let saved = try await parents.choice(itemId: "m1")
        let childs = try await setup.repository(FakeLibraryApi(), as: childSession(maxAge: nil))
            .choice(itemId: "m1")

        XCTAssertEqual(saved, choice)
        XCTAssertNil(childs)
    }

    // MARK: - A sub account's own watching

    func testTheParentsProgressIsntTheSubAccounts() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.detailsAnswer = parentsDune
        server.homeAnswer = shelvesOf((.continueWatching, [parentsDune]))
        let library = setup.repository(server, as: childSession(maxAge: nil))

        let opened = try await library.details(itemId: "m1").value()
        let home = try await library.fetchHome().value()

        XCTAssertNil(opened.userData.resumePosition)
        XCTAssertTrue(home.isEmpty, "nothing started: no Continue watching")
    }

    func testItsOwnWatchingStaysOnTheDevice() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.detailsAnswer = parentsDune
        server.homeAnswer = Shelves()
        let library = setup.repository(server, as: childSession(maxAge: nil))

        library.reportPlayback(report: playback(.progress, 20))
        await library.reporting.finished()
        XCTAssertEqual(server.reports, [])
        let home = try await library.fetchHome().value()
        XCTAssertEqual(home[.continueWatching]?.first?.userData.resumePosition, minutes(20))

        library.reportPlayback(report: playback(.stopped, 140))
        await library.reporting.finished()
        let watched = try await library.details(itemId: "m1").value()
        XCTAssertTrue(watched.userData.played)
        XCTAssertNil(watched.userData.resumePosition)
        let after = try await library.fetchHome().value()
        XCTAssertNil(after[.continueWatching])
    }

    func testAWatchCountsOncePerSignInAndNotWhenStartedPastTheEnd() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.detailsAnswer = dune
        for _ in 0..<2 {
            let library = setup.repository(server, as: childSession(maxAge: nil))
            library.reportPlayback(report: playback(.started, 0))
            library.reportPlayback(report: playback(.stopped, 149))
            library.reportPlayback(report: playback(.stopped, 149))
            await library.reporting.finished()
        }
        let library = setup.repository(server, as: childSession(maxAge: nil))
        library.reportPlayback(report: playback(.started, 149, id: "m2"))
        library.reportPlayback(report: playback(.stopped, 149, id: "m2"))
        await library.reporting.finished()

        let rewatched = try await library.rewatched(limit: 5)
        let progress = try await setup.items.progress(account: childKey)

        XCTAssertEqual(rewatched.map(\.id), ["m1"])
        XCTAssertEqual(progress["m1"]?.watches, 2)
        XCTAssertEqual(progress["m2"]?.watches, 0)
        XCTAssertEqual(library.playedThisSignIn, ["m2"])
    }

    func testTheOwnersReportsGoToTheServer() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.reportsAnswer = true
        let library = setup.repository(server)
        library.reportPlayback(report: playback(.progress, 20))
        await library.reporting.finished()
        XCTAssertEqual(server.reports.count, 1)
    }

    // MARK: - The owner's lists, saved

    func testOnlyTheOwnersListsAreSavedForCommonSense() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.allAnswer = [item("m1", "Dune", runtime: minutes(155))]

        _ = await setup.repository(server, as: childSession(maxAge: nil)).fetchAll(type: .movies)
        let afterChild = try await setup.catalog.runtimes(owner: owner)
        _ = await setup.repository(server).fetchAll(type: .movies)
        let saved = try await setup.catalog.items(owner: owner, itemIds: ["m1"])

        XCTAssertEqual(afterChild, [:])
        XCTAssertEqual(saved.map(\.title), ["Dune"])
        XCTAssertEqual(saved.first?.runtimeMs, 155 * 60_000)
    }

    // MARK: - Trakt

    func testWatchedOnTraktShowsAsWatched() async throws {
        let setup = try await LibrarySetup()
        setup.trakt.watchedBy[parentKey] = TraktWatched(
            movies: [TraktIds(tmdb: 603)],
            episodes: [.episode(show: TraktIds(tvdb: 121361), season: 1, number: 1)],
        )
        let server = FakeLibraryApi()
        server.allAnswer = [matrix, dune, pilot]
        server.detailsAnswer = thrones

        let titles = try await setup.repository(server).fetchAll(type: .movies).value()

        XCTAssertEqual(titles.map(\.userData.played), [true, false, true])
    }

    func testPlayingScrobblesOnlyWhenItChanges() async throws {
        let setup = try await LibrarySetup()
        setup.trakt.linked = [parentKey]
        let server = FakeLibraryApi()
        server.detailsAnswer = matrix
        server.reportsAnswer = true
        let library = setup.repository(server)

        library.reportPlayback(report: playback(.started, 0, id: "m9", length: 136))
        library.reportPlayback(report: playback(.progress, 10, id: "m9", length: 136))
        library.reportPlayback(
            report: playback(.progress, 20, id: "m9", length: 136, paused: true)
        )
        library.reportPlayback(
            report: playback(.progress, 20, id: "m9", length: 136, paused: true)
        )
        library.reportPlayback(report: playback(.stopped, 130, id: "m9", length: 136))
        await library.reporting.finished()

        XCTAssertEqual(setup.trakt.scrobbles.map(\.action), [.start, .pause, .stop])
        XCTAssertEqual(setup.trakt.scrobbles.first?.media, .movie(TraktIds(tmdb: 603)))
    }

    func testMarkingWatchedGoesToTrakt() async throws {
        let setup = try await LibrarySetup()
        setup.trakt.linked = [parentKey]
        let server = FakeLibraryApi()
        server.detailsAnswer = matrix
        server.setPlayedAnswers = true

        _ = await setup.repository(server).setPlayed(itemId: "m9", played: true)

        XCTAssertEqual(setup.trakt.marked.map { $0.0 }, [.movie(TraktIds(tmdb: 603))])
        XCTAssertEqual(setup.trakt.marked.map { $0.1 }, [true])
    }

    // MARK: - Saves outlive the screen

    func testAMarkFinishesAfterItsScreenIsGone() async throws {
        let setup = try await LibrarySetup()
        setup.trakt.linked = [parentKey]
        let gate = Gate()
        let server = FakeLibraryApi()
        server.detailsAnswer = matrix
        server.setPlayedAnswers = true
        server.setPlayedGate = gate
        let library = setup.repository(server)
        let screen = Task { await library.setPlayed(itemId: "m9", played: true) }

        screen.cancel()
        await gate.open()
        _ = await screen.value

        XCTAssertEqual(setup.trakt.marked.map { $0.1 }, [true])
    }

    // MARK: - One session, one library

    func testASessionKeepsItsObjectsAndTheNextGetsItsOwn() async throws {
        let setup = try await LibrarySetup()
        let first = SessionGraph(active: ownerSession(), library: FakeLibraryApi())
        let second = SessionGraph(active: ownerSession(), library: FakeLibraryApi())

        let one = setup.providers.library(for: first).repository as AnyObject
        let again = setup.providers.library(for: first).repository as AnyObject
        let next = setup.providers.library(for: second).repository as AnyObject

        XCTAssertTrue(one === again)
        XCTAssertFalse(one === next)
    }

    // MARK: - Reports of bad endings

    func testAnEndingReportIsSavedWithTheShowsName() async throws {
        let setup = try await LibrarySetup()
        let server = FakeLibraryApi()
        server.detailsAnswer = bluey
        let session = setup.signIn(server, as: ownerSession())
        let saved = expectation(description: "saved")

        session.endingReports.report(
            item: item(
                "e3",
                "Keepy Uppy",
                .episode,
                series: "s1",
                season: 1,
                episode: 3,
                runtime: minutes(7),
            ),
            positionMs: 90_000,
        ) { saved.fulfill() }
        await fulfillment(of: [saved], timeout: 5)

        let reports = try await setup.reports.unsent()
        XCTAssertEqual(reports.map(\.title), ["Bluey · S1 · E3 · Keepy Uppy"])
        XCTAssertEqual(reports.map(\.positionMs), [90_000])
        XCTAssertEqual(reports.map(\.runtimeMs), [7 * 60_000])
        XCTAssertEqual(reports.map(\.accountName), ["First"])
    }
}
