// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import SdkApi
import SwiftMultiplatformHttp
import XCTest

@testable import SdkPlex

final class PlexLibraryTest: XCTestCase {
    private static let secret = "token-placeholder"
    private static let sections = """
        {"MediaContainer": {"Directory": [
            {"key": "1", "title": "Films", "type": "movie"},
            {"key": "2", "title": "Shows", "type": "show"},
            {"key": "3", "title": "Songs", "type": "artist"},
            {"key": "4", "title": "More Films", "type": "movie"}]}}
        """

    private let signedOut = Calls()

    func testMovieAndShowLibrariesOnly() async {
        let result = await library(plex()).libraries()

        XCTAssertEqual(result.contentOrNil?.map(\.id), ["1", "2", "4"])
        XCTAssertEqual(result.contentOrNil?.map(\.type), [.movies, .shows, .movies])
    }

    func testEverythingOfAKindIsMergedByTitle() async {
        let http = plex()

        let result = await library(http).fetchAll(type: .movies)

        XCTAssertEqual(
            result.contentOrNil?.map(\.name),
            ["Élite Harbour", "The Paper Lantern", "Quiet Pier"],
        )
        XCTAssertEqual(result.contentOrNil?.map(\.libraryId), ["1", "1", "4"])
        XCTAssertTrue(
            http.requests.contains {
                $0.url.contains("X-Plex-Container-Start=0&X-Plex-Container-Size=500")
            }
        )
    }

    func testAnAgeLimitAsksPlexToLeaveRatingsOut() async {
        let http = plex()
        let limited = PlexLibraryApi(
            client: client(http),
            sessionProvider: { session },
            onUnauthorized: {},
            ceiling: RatingCeiling.forAge(13),
        )

        _ = await limited.fetchAll(type: .movies)
        _ = await limited.randomEpisodes(count: 3)

        XCTAssertTrue(
            http.requests.contains { $0.url.contains("contentRating%21=R%2CTV-MA%2CNC-17") }
        )
        XCTAssertTrue(http.requests.contains { $0.url.contains("type=4&show.contentRating%21=") })
    }

    func testHomeShelves() async {
        let result = await library(plex()).fetchHome()

        XCTAssertEqual(result.contentOrNil?.keys, [.continueWatching, .latest])
    }

    func testTheWaysToPlay() async throws {
        let result = await library(plex())
            .possibleStreams(itemId: "101", versionId: "501", audioId: "702", subtitleId: nil)

        let streams = try XCTUnwrap(result.contentOrNil)
        XCTAssertEqual(streams.map(\.method), [.directPlay, .transcode])
        XCTAssertEqual(streams[0].url, "http://plex.example:32400/library/parts/601/1/file.mkv")
        XCTAssertEqual(streams[0].headers["X-Plex-Token"], Self.secret)
        XCTAssertTrue(
            streams[1].url
                .hasPrefix("http://plex.example:32400/video/:/transcode/universal/start.m3u8?")
        )
        XCTAssertTrue(streams[1].url.hasSuffix("&audioStreamID=702&subtitles=none"))
        XCTAssertEqual(streams[1].headers["X-Plex-Session-Identifier"], streams[1].playSessionId)
    }

    func testPlexIsToldWhichBrowserItIsOnlyInOne() async {
        let calls = signedOut
        let api = PlexLibraryApi(
            client: client(plex()),
            sessionProvider: { session },
            onUnauthorized: { await calls.add() },
            browserName: { "Firefox" },
        )
        let inBrowser = await api.possibleStreams(
            itemId: "101",
            versionId: "501",
            audioId: nil,
            subtitleId: nil,
        )
        XCTAssertEqual(inBrowser.contentOrNil?.last?.headers["X-Plex-Platform"], "Firefox")
        let elsewhere = await library(plex())
            .possibleStreams(itemId: "101", versionId: "501", audioId: nil, subtitleId: nil)
        XCTAssertEqual(elsewhere.contentOrNil?.last?.headers["X-Plex-Platform"], "Android TV")
    }

    func testTheNeighbouringEpisodes() async {
        let api = library(plex())

        let next = await api.nextEpisode(episodeId: "201")
        let before = await api.previousEpisode(episodeId: "201")

        XCTAssertEqual(next.contentOrNil??.id, "202")
        XCTAssertNil(before.contentOrNil ?? nil)
        XCTAssertNil(before.errorOrNil)
    }

    func testARejectedTokenEndsTheSession() async {
        let api = library(FakeHttp { _ in FakeHttp.Reply("", status: 401) })

        let result = await api.libraries()

        XCTAssertEqual(result.errorOrNil, .unauthorized)
        let count = await signedOut.count
        XCTAssertEqual(count, 1)
    }

    func testPlexKeepsNoFavourites() async {
        let result = await library(plex()).favorites()

        XCTAssertEqual(result.errorOrNil, .notSupported(what: "keep favourites"))
    }

    func testNoRequestOrPictureUrlCarriesTheToken() async {
        let http = plex()
        let api = library(http)

        _ = await api.libraries()
        _ = await api.fetchHome()
        _ = await api.fetchAll(type: .movies)
        _ = await api.randomItems(type: .movies, count: 2)
        _ = await api.search(query: "lantern")
        let details = await api.details(itemId: "101")
        _ = await api.similar(itemId: "101")
        _ = await api.extras(itemId: "101")
        _ = await api.episodes(seriesId: "200")
        _ = await api.setPlayed(itemId: "101", played: true)
        let streams = await api.possibleStreams(itemId: "101", versionId: nil)

        XCTAssertGreaterThan(http.requests.count, 10)
        XCTAssertFalse(http.requests.contains { $0.url.contains(Self.secret) })
        XCTAssertTrue(http.requests.allSatisfy { $0.headers["X-Plex-Token"] == Self.secret })
        XCTAssertFalse((streams.contentOrNil ?? []).contains { $0.url.contains(Self.secret) })
        XCTAssertFalse(
            String(describing: details).split(separator: " ")
                .contains { $0.contains("://") && $0.contains(Self.secret) }
        )
    }

    private func library(_ http: any HttpClient) -> PlexLibraryApi {
        let calls = signedOut
        return PlexLibraryApi(
            client: client(http),
            sessionProvider: { session },
            onUnauthorized: { await calls.add() },
        )
    }

    private func plex() -> FakeHttp {
        let other = """
            {"MediaContainer": {"totalSize": 1, "Metadata": [{"ratingKey": "103", "type": "movie", "title": "Quiet Pier"}]}}
            """
        return fakePlex([
            "/library/sections": FakeHttp.Reply(Self.sections),
            "/library/sections/1/all": FakeHttp.Reply(PlexSamples.movies),
            "/library/sections/2/all": FakeHttp.Reply(PlexSamples.episodes),
            "/library/sections/4/all": FakeHttp.Reply(other),
            "/library/onDeck": FakeHttp.Reply(PlexSamples.episodes),
            "/library/recentlyAdded": FakeHttp.Reply(PlexSamples.movies),
            "/library/metadata/101": FakeHttp.Reply(PlexSamples.movies),
            "/library/metadata/201": FakeHttp.Reply(PlexSamples.episodes),
            "/library/metadata/200/allLeaves": FakeHttp.Reply(PlexSamples.episodes),
        ])
    }
}
