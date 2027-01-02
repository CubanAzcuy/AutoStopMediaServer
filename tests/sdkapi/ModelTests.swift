import SdkApi
import XCTest

final class ExternalIdsTests: XCTestCase {
    func testABlankGuidIsNoId() {
        XCTAssertEqual(
            ExternalIds.fromGuids(["imdb://", "tmdb://", "tvdb:// "]),
            ExternalIds.none,
        )
    }

    func testGuidsAreReadByScheme() {
        XCTAssertEqual(
            ExternalIds.fromGuids(["imdb://tt0000603", "tmdb://603"]),
            ExternalIds(tmdb: 603, imdb: "tt0000603"),
        )
    }

    func testProvidersAreReadInAnyCase() {
        XCTAssertEqual(
            ExternalIds.fromProviders(["tmdb": "603", "IMDB": "tt0000603", "Tvdb": nil]),
            ExternalIds(tmdb: 603, imdb: "tt0000603"),
        )
    }
}

final class RatingCeilingTests: XCTestCase {
    func testTheServerIsAskedForOneRatingStepAboveTheAge() {
        XCTAssertEqual(RatingCeiling.forAge(2)?.highest, "TV-Y")
        XCTAssertEqual(RatingCeiling.forAge(4)?.highest, "TV-G")
        XCTAssertEqual(RatingCeiling.forAge(5)?.highest, "TV-Y7")
        XCTAssertEqual(RatingCeiling.forAge(7)?.highest, "PG")
        // 10: PG-13 too, since Common Sense can call one fine at 10.
        XCTAssertEqual(RatingCeiling.forAge(10)?.highest, "PG-13")
        XCTAssertEqual(RatingCeiling.forAge(13)?.highest, "TV-14")
        XCTAssertEqual(RatingCeiling.forAge(16)?.highest, "R")
    }

    func testSeventeenAndOverAsksForEverything() {
        XCTAssertNil(RatingCeiling.forAge(17))
    }

    func testPlexIsToldWhatToLeaveOut() {
        XCTAssertEqual(RatingCeiling.forAge(10)?.excluded, ["TV-14", "R", "TV-MA", "NC-17"])
    }

    func testAgesOfRatings() {
        XCTAssertEqual(officialRatingAge(" us-pg-13 "), 13)
        XCTAssertEqual(officialRatingAge("TV-MA"), 17)
        XCTAssertNil(officialRatingAge("NR"))
        XCTAssertNil(officialRatingAge(nil))
    }
}

final class LibraryModelTests: XCTestCase {
    func testAddresses() {
        XCTAssertEqual(
            normalizeServerAddress("  192.168.1.20:8096// "),
            "http://192.168.1.20:8096",
        )
        XCTAssertEqual(normalizeServerAddress("https://media.example/"), "https://media.example")
    }

    func testIds() throws {
        XCTAssertEqual(
            try "0F8FAD5B-D9CB-469F-A165-70867728950E".toUUIDString(),
            "0f8fad5b-d9cb-469f-a165-70867728950e",
        )
        XCTAssertThrowsError(try "12345".toUUIDString())
        XCTAssertThrowsError(try "0f8fad5bd9cb469fa16570867728950e".toUUIDString())
    }

    func testResolutionsAndNames() {
        XCTAssertEqual(Resolution.from(width: 3840, height: 1600), .uhd4K)
        XCTAssertEqual(Resolution.from(width: 1920, height: 800), .fhd1080p)
        XCTAssertEqual(Resolution.from(width: nil, height: nil), .unknown)
        XCTAssertEqual(
            VideoTrack(
                id: "1",
                width: 3840,
                height: 2160,
                range: .dolbyVision,
                dolbyVision: DolbyVision(profile: 8),
            )
            .describe(),
            "4K Dolby Vision P8",
        )
        XCTAssertEqual(VideoTrack(id: "1", height: 1080, range: .hdr10).describe(), "1080p HDR10")
    }

    func testTheBestVideoIsTheLargestAndThenHdr() {
        let versions = [
            MediaVersion(
                id: "a",
                name: "a",
                video: VideoTrack(id: "1", height: 1080, range: .hdr10),
            ),
            MediaVersion(id: "b", name: "b", video: VideoTrack(id: "2", height: 2160)),
            MediaVersion(
                id: "c",
                name: "c",
                video: VideoTrack(id: "3", height: 2160, range: .hdr10),
            ),
        ]
        let item = MediaItem(
            id: "m",
            name: "The Film",
            year: 2000,
            type: .movie,
            libraryId: nil,
            versions: versions,
        )
        XCTAssertEqual(item.bestVideo?.id, "3")
        XCTAssertEqual(item.sortName, "The Film")
    }

    func testPicturesFallBack() {
        XCTAssertEqual(Artwork(backdrop: "b").tall, "b")
        XCTAssertEqual(Artwork(poster: "p").wide, "p")
        XCTAssertNil(Artwork.none.tall)
    }

    func testShelvesKeepTheirOrderAndLeaveOutEmptyOnes() {
        let item = MediaItem(id: "m", name: "Film", year: nil, type: .movie, libraryId: nil)
        let shelves = shelvesOf((.latest, [item]), (.tv, []), (.continueWatching, [item]))
        XCTAssertEqual(shelves.keys, [.latest, .continueWatching])
        XCTAssertEqual(shelves[.latest], [item])
        XCTAssertNil(shelves[.tv])
    }
}

final class StateHolderTests: XCTestCase {
    func testReadersGetTheCurrentValueThenEachNewOne() async {
        let holder = StateHolder(1)
        var values = holder.values.makeAsyncIterator()
        let first = await values.next()
        XCTAssertEqual(first, 1)
        holder.value = 2
        let second = await values.next()
        XCTAssertEqual(second, 2)
        holder.value = 2
        holder.update { $0 += 1 }
        let third = await values.next()
        XCTAssertEqual(third, 3)
        XCTAssertEqual(holder.value, 3)
    }

    func testChangesAtOnceAreAllKept() async {
        let holder = StateHolder(0)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<200 { group.addTask { holder.update { $0 += 1 } } }
        }
        XCTAssertEqual(holder.value, 200)
    }

    func testTheReadersEndWithTheHolder() async {
        var holder: StateHolder<Int>? = StateHolder(1)
        let values = holder!.values
        holder = nil
        var seen: [Int] = []
        for await value in values { seen.append(value) }
        XCTAssertEqual(seen, [1])
    }
}
