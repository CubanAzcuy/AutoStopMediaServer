// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import Foundation
import SdkApi
import SwiftMultiplatformHttp
import XCTest

@testable import SdkPlex

final class PlexParsingTest: XCTestCase {
    private let plexClient = client(fakePlex([:]))

    func testIdentityIsInsideTheEnvelope() throws {
        let identity = try decode(PlexEnvelope<IdentityContainer>.self, PlexSamples.identity)
            .mediaContainer

        XCTAssertEqual(identity.machineIdentifier, "machine-placeholder")
        XCTAssertEqual(identity.version, "1.41.0.1234-abcdef")
    }

    func testAMovieListingBecomesMovies() throws {
        let movies = try items(PlexSamples.movies)

        XCTAssertEqual(movies.map(\.name), ["The Paper Lantern", "Élite Harbour"])
        let first = movies[0]
        XCTAssertEqual(first.genres, ["Drama"])
        XCTAssertEqual(first.sortName, "Paper Lantern")
        XCTAssertEqual(first.ratings, Ratings(community: 8.1, critic: 74))
        XCTAssertEqual(first.runtime, .milliseconds(5_400_000))
        XCTAssertEqual(first.externalIds.tmdb, 101)
        XCTAssertEqual(first.externalIds.imdb, "tt0000101")
        XCTAssertNil(movies[1].externalIds.imdb)
        XCTAssertEqual(first.versions.count, 1)
        let version = first.versions[0]
        XCTAssertEqual(version.bitrateBps, 9_000_000)
        XCTAssertEqual(version.name, "1080p Dolby Vision P8")
        XCTAssertEqual(version.video?.id, "701")
        XCTAssertEqual(version.video?.dolbyVision?.profile, 8)
        XCTAssertEqual(version.video?.dolbyVision?.fallback, .hdr10)
        XCTAssertEqual(version.video?.dolbyVision?.hasEnhancementLayer, false)
        XCTAssertEqual(version.audio.map(\.isDefault), [true])
        XCTAssertEqual(version.subtitles.map(\.isForced), [true])
        XCTAssertEqual(version.subtitles.map(\.isDefault), [false])
        XCTAssertEqual(
            version.subtitles.first?.url,
            "http://plex.example:32400/library/streams/703",
        )
        XCTAssertNil(movies[1].year)
    }

    func testPictureUrlsCarryNoToken() throws {
        let first = try items(PlexSamples.movies)[0]

        XCTAssertEqual(
            first.artwork.poster,
            "http://plex.example:32400/library/metadata/101/thumb/1",
        )
        XCTAssertEqual(first.people.map(\.imageUrl), ["https://images.example/ada.jpg"])
    }

    func testAShowsEpisodes() throws {
        let episodes = try items(PlexSamples.episodes)

        XCTAssertEqual(episodes.map(\.episodeNumber), [1, 2])
        XCTAssertEqual(episodes.map(\.seriesId), ["200", "200"])
        XCTAssertTrue(episodes[0].userData.played)
        XCTAssertEqual(episodes[1].userData.resumePosition, .milliseconds(61_000))
        XCTAssertEqual(
            episodes[0].artwork.thumb,
            "http://plex.example:32400/library/metadata/201/thumb/1?width=320",
        )
    }

    func testARowWithoutAnIdIsSkippedNotFatal() throws {
        let reply =
            #"{"MediaContainer": {"Metadata": [{"type": "movie"}, {"ratingKey": "1", "type": "movie"}]}}"#

        XCTAssertEqual(try items(reply).map(\.id), ["1"])
    }

    func testResourcesAreABareList() throws {
        let resources = try decode([PlexResource].self, PlexSamples.resources)

        XCTAssertEqual(resources.map(\.isServer), [true, false])
        XCTAssertTrue(resources[0].owned)
        XCTAssertFalse(resources[1].owned)
        XCTAssertEqual(resources[0].connections?.map(\.local), [true, false])
        XCTAssertEqual(resources[0].connections?.map(\.relay), [false, true])
        XCTAssertNil(resources[1].connections)
    }

    func testBooleansComeThreeWays() throws {
        let reply =
            #"[{"owned": true}, {"owned": 1}, {"owned": "1"}, {"owned": "true"}, {"owned": 0}, {"owned": "0"}, {"owned": null}, {}]"#

        XCTAssertEqual(
            try decode([PlexResource].self, reply).map(\.owned),
            [true, true, true, true, false, false, false, false],
        )
    }

    func testEveryPageIsRead() async throws {
        let all = (1...5).map { PlexMetadata(ratingKey: String($0)) }

        let read = try await readAllPages(pageSize: 2) { start in
            MetadataContainer(
                metadata: Array(all.dropFirst(start).prefix(2)),
                totalSize: all.count,
            )
        }

        XCTAssertEqual(read, all)
    }

    func testAListThatStopsShortFails() async {
        do {
            _ = try await readAllPages(pageSize: 2) { start in
                MetadataContainer(
                    metadata: start == 0 ? [PlexMetadata(ratingKey: "1")] : [],
                    totalSize: 3,
                )
            }
            XCTFail("a shortened list was accepted")
        } catch {}
    }

    func testTitlesSortIgnoringCaseAndAccents() throws {
        let reply = """
            {"MediaContainer": {"Metadata": [
                {"ratingKey": "1", "type": "movie", "title": "Zulu"},
                {"ratingKey": "2", "type": "movie", "title": "eXistenZ"},
                {"ratingKey": "3", "type": "movie", "title": "Élite"},
                {"ratingKey": "4", "type": "movie", "title": "Falcon"}]}}
            """

        XCTAssertEqual(
            try items(reply).sortedByTitle().map(\.name),
            ["Élite", "eXistenZ", "Falcon", "Zulu"],
        )
    }

    func testArticlesLeaveTheSortNameOnlyAsWholeWords() throws {
        let reply = """
            {"MediaContainer": {"Metadata": [
                {"ratingKey": "1", "type": "movie", "title": "An  Ember"},
                {"ratingKey": "2", "type": "movie", "title": "Another Ember"},
                {"ratingKey": "3", "type": "movie", "title": "A Kite", "titleSort": "Kite, A"}]}}
            """

        XCTAssertEqual(try items(reply).map(\.sortName), ["Ember", "Another Ember", "Kite, A"])
    }

    func testCornerColoursAreAveraged() {
        let metadata = PlexMetadata(
            ratingKey: "1",
            ultraBlurColors: PlexUltraBlurColors(topLeft: "000000", topRight: "#204060"),
        )

        XCTAssertEqual(plexClient.toArtwork(metadata, session: session).posterColor, 0x102030)
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ reply: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(reply.utf8))
    }

    private func items(_ reply: String) throws -> [MediaItem] {
        let container = try decode(PlexEnvelope<MetadataContainer>.self, reply).mediaContainer
        return container.metadata.compactMap {
            plexClient.toMediaItem($0, session: session, libraryId: "1")
        }
    }
}
