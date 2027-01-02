// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import SdkApi
import SwiftMultiplatformHttp
import XCTest

@testable import SdkJellyfin

final class LibraryApiTests: XCTestCase {
    private let movie = """
        {"Id":"aaaaaaaabbbbccccddddeeeeeeeeeeee","Name":"A Film","Type":"Movie","ProductionYear":1999,"SortName":"film",
         "CommunityRating":7.5,"CriticRating":83.6,"RunTimeTicks":72000000000,"ProviderIds":{"Tmdb":"603","Imdb":"tt0000001","Other":null},
         "ImageTags":{"Primary":"p1"},"BackdropImageTags":["b1"],"ImageBlurHashes":{"Primary":{"p1":"LEHV6nWB2yk8"}},
         "UserData":{"Played":false,"IsFavorite":true,"PlaybackPositionTicks":600000000},
         "People":[{"Id":"99999999999999999999999999999999","Name":"Someone","Type":"GuestStar","Role":"Hero","PrimaryImageTag":"f1"}],
         "Chapters":[{"StartPositionTicks":0,"Name":"Start","ImageTag":"c1"}],
         "MediaSources":[{"Id":"src1","Container":"mkv","Bitrate":5000000,"MediaStreams":[
            {"Type":"Video","Index":0,"Codec":"hevc","Width":3840,"Height":1600,"VideoRangeType":"DOVIWithHDR10","DvProfile":8,"DvLevel":6},
            {"Type":"Audio","Index":1,"Codec":"truehd","Language":"eng","DisplayTitle":"English","Channels":8,"ChannelLayout":"7.1",
             "AudioSpatialFormat":"DolbyAtmos","IsDefault":true},
            {"Type":"Subtitle","Index":2,"Codec":"subrip","Language":"eng","IsExternal":true},
            {"Type":"Subtitle","Index":3,"Codec":"PGSSUB","IsForced":true}]}]}
        """

    func testLibrariesAreOnlyMoviesAndShows() async throws {
        let http = server([
            "GET /UserViews": (
                200,
                """
                {"Items":[{"Id":"aaaaaaaabbbbccccddddeeeeeeeeeeee","Name":"Films","CollectionType":"movies"},
                          {"Id":"b","Name":"Music","CollectionType":"music"},{"Id":"c","Name":"Series","CollectionType":"tvshows"}]}
                """,
            )
        ])
        let libraries = try content(await library(http).libraries())
        XCTAssertEqual(
            libraries,
            [
                Library(id: Made.movieUuid, name: "Films", type: .movies),
                Library(id: "c", name: "Series", type: .shows),
            ],
        )
        XCTAssertEqual(http.requests[0].url, "\(Made.address)/UserViews?userId=\(Made.userUuid)")
        XCTAssertTrue(
            http.requests[0].headers["Authorization"]!.hasSuffix(#"Token="made-up-token""#)
        )
        assertNoToken(http)
    }

    func testDetailsWithVersionsAndTracks() async throws {
        let http = server(["GET /Items/\(Made.movieUuid)": (200, movie)])
        let item = try content(await library(http).details(itemId: Made.movieUuid))
        XCTAssertEqual(item.id, Made.movieUuid)
        XCTAssertEqual(item.sortName, "film")
        XCTAssertEqual(item.runtime, .seconds(7200))
        XCTAssertEqual(item.ratings, Ratings(community: 7.5, critic: 84))
        XCTAssertEqual(item.externalIds, ExternalIds(tmdb: 603, imdb: "tt0000001"))
        XCTAssertEqual(item.userData, UserData(isFavorite: true, resumePosition: .seconds(60)))
        XCTAssertEqual(
            item.artwork.poster,
            "\(Made.address)/Items/\(Made.movieUuid)/Images/Primary?tag=p1",
        )
        XCTAssertEqual(
            item.artwork.backdrop,
            "\(Made.address)/Items/\(Made.movieUuid)/Images/Backdrop?tag=b1",
        )
        XCTAssertEqual(item.artwork.posterColor, 0x979695)
        XCTAssertEqual(item.people.first?.kind, .actor)
        XCTAssertEqual(
            item.chapters.first?.imageUrl,
            "\(Made.address)/Items/\(Made.movieUuid)/Images/Chapter/0?tag=c1",
        )

        let version = try XCTUnwrap(item.versions.first)
        XCTAssertEqual(version.name, "4K Dolby Vision P8")
        XCTAssertEqual(version.bitrateBps, 5_000_000)
        XCTAssertEqual(
            version.video?.dolbyVision,
            DolbyVision(profile: 8, level: 6, fallback: .hdr10),
        )
        XCTAssertEqual(
            version.audio,
            [
                AudioTrack(
                    id: "1",
                    language: "eng",
                    title: "English",
                    codec: "truehd",
                    channels: 8,
                    layout: "7.1",
                    spatial: .dolbyAtmos,
                    isDefault: true,
                )
            ],
        )
        XCTAssertEqual(
            version.subtitles.map(\.url),
            ["\(Made.address)/Videos/\(Made.movieUuid)/src1/Subtitles/2/0/Stream.vtt", nil],
        )
        XCTAssertTrue(version.subtitles[1].isForced)
        XCTAssertEqual(
            version.subtitles.map(\.picturesUrl),
            [nil, "\(Made.address)/Videos/\(Made.movieUuid)/src1/Subtitles/3/0/Stream.pgssub"],
        )
        assertNoToken(http)
    }

    func testAnEpisodeUsesItsSeriesPoster() async throws {
        let http = server([
            "GET /Items/\(Made.movieUuid)": (
                200,
                """
                {"Id":"\(Made.movieId)","Name":"Pilot","Type":"Episode","IndexNumber":1,"ParentIndexNumber":2,"SeriesId":"\(Made.userId)",
                 "SeriesPrimaryImageTag":"s1","ImageTags":{"Primary":"own"}}
                """,
            )
        ])
        let item = try content(await library(http).details(itemId: Made.movieUuid))
        XCTAssertEqual([item.seasonNumber, item.episodeNumber], [2, 1])
        XCTAssertEqual(
            item.artwork.poster,
            "\(Made.address)/Items/\(Made.userUuid)/Images/Primary?tag=s1",
        )
        XCTAssertEqual(
            item.artwork.thumb,
            "\(Made.address)/Items/\(Made.movieUuid)/Images/Primary?tag=own",
        )
    }

    func testAKindWeDoNotShowIsNotFound() async {
        let http = server([
            "GET /Items/\(Made.movieUuid)": (200, #"{"Id":"\#(Made.movieId)","Type":"Season"}"#)
        ])
        let result = await library(http).details(itemId: Made.movieUuid)
        XCTAssertEqual(result, .error(.notFound(what: "Item \(Made.movieUuid)")))
    }

    func testAnIdThatIsNoUuidIsAnError() async {
        let result = await library(server([:])).details(itemId: "../x")
        guard case .error(.invalidResponse) = result else { return XCTFail("\(result)") }
    }

    func testA401EndsTheSession() async {
        let ended = Ended()
        let result = await library(server(["GET /UserViews": (401, "")]), ended: ended).libraries()
        XCTAssertEqual(result, .error(.unauthorized))
        XCTAssertEqual(ended.times, 1)
    }

    func testTheCeilingIsAskedFor() async throws {
        let http = server(["GET /Items": (200, #"{"Items":[]}"#)])
        _ = try content(
            await library(http, ceiling: RatingCeiling.forAge(12)).search(query: "a & b")
        )
        let url = http.requests[0].url
        XCTAssertTrue(url.contains("maxOfficialRating=PG-13"), url)
        XCTAssertTrue(url.contains("searchTerm=a%20%26%20b"), url)
        XCTAssertTrue(
            url.contains("includeItemTypes=Movie&includeItemTypes=Series&includeItemTypes=Episode"),
            url,
        )
    }

    func testFetchAllReadsPageByPageAndKeepsOnlyTheVideo() async throws {
        let page = (0..<200)
            .map { index in
                #"{"Id":"item\#(index)","Type":"Movie","MediaSources":[{"Id":"s","MediaStreams":[{"Type":"Audio"}]}]}"#
            }
        let first = #"{"Items":[\#(page.joined(separator: ","))]}"#
        let http = FakeHttp { request in
            FakeHttp.Reply(
                request.url.contains("startIndex=0&")
                    ? first
                    : #"{"Items":[{"Id":"item1","Type":"Movie"},{"Id":"last","Type":"Movie"}]}"#
            )
        }
        let titles = try content(await library(http).fetchAll(type: .movies))
        XCTAssertEqual(titles.count, 201)
        XCTAssertTrue(titles[0].versions[0].audio.isEmpty)
        XCTAssertEqual(http.requests.count, 2)
        XCTAssertTrue(http.requests[1].url.contains("startIndex=200"))
    }

    func testHomeHasResumeAndLatest() async throws {
        let http = server([
            "GET /UserItems/Resume": (200, #"{"Items":[{"Id":"r","Type":"Episode"}]}"#),
            "GET /Items/Latest": (200, #"[{"Id":"l","Type":"Movie"},{"Id":"m","Type":"Audio"}]"#),
        ])
        let shelves = try content(await library(http).fetchHome())
        XCTAssertEqual(shelves.keys, [.continueWatching, .latest])
        XCTAssertEqual(shelves[.latest]?.map(\.id), ["l"])
    }

    func testTheNextEpisode() async throws {
        let http = server([
            "GET /Items/\(Made.movieUuid)": (
                200, #"{"Id":"\#(Made.movieId)","Type":"Episode","SeriesId":"\#(Made.userId)"}"#,
            ),
            "GET /Shows/\(Made.userUuid)/Episodes": (
                200,
                #"{"Items":[{"Id":"\#(Made.movieId)","Type":"Episode"},{"Id":"next","Type":"Episode"}]}"#,
            ),
        ])
        let next = try content(await library(http).nextEpisode(episodeId: Made.movieUuid))
        XCTAssertEqual(next?.id, "next")
        XCTAssertTrue(http.requests[1].url.contains("adjacentTo=\(Made.movieUuid)"))
        let previous = try content(await library(http).previousEpisode(episodeId: Made.movieUuid))
        XCTAssertNil(previous)
    }

    func testMarks() async throws {
        let http = server([
            "POST /UserPlayedItems/\(Made.movieUuid)": (200, "{}"),
            "DELETE /UserFavoriteItems/\(Made.movieUuid)": (200, "{}"),
        ])
        try content(await library(http).setPlayed(itemId: Made.movieUuid, played: true))
        try content(await library(http).setFavorite(itemId: Made.movieUuid, favorite: false))
        assertNoToken(http)
    }

    func testStreamsCarryTheTokenOnlyInTheHeader() async throws {
        let http = server([
            "POST /Items/\(Made.movieUuid)/PlaybackInfo": (
                200,
                """
                {"PlaySessionId":"play1","MediaSources":[{"Id":"src1","Container":"mkv","ETag":"e1","SupportsDirectPlay":true,
                 "TranscodingUrl":"/videos/x/master.m3u8?MediaSourceId=src1&ApiKey=made-up-token","TranscodingSubProtocol":"hls",
                 "TranscodingContainer":"ts"}]}
                """,
            )
        ])
        let streams = try content(
            await library(http)
                .possibleStreams(
                    itemId: Made.movieUuid,
                    versionId: "src1",
                    audioId: "1",
                    subtitleId: nil,
                )
        )
        XCTAssertEqual(streams.map(\.method), [.directPlay, .transcode])
        XCTAssertEqual(
            streams[0].url,
            "\(Made.address)/Videos/\(Made.movieUuid)/stream?static=true&mediaSourceId=src1&playSessionId=play1&tag=e1",
        )
        XCTAssertEqual(streams[1].url, "\(Made.address)/videos/x/master.m3u8?MediaSourceId=src1")
        XCTAssertEqual(streams[1].format, .hls)
        XCTAssertTrue(streams[1].headers["Authorization"]!.contains(Made.token))
        let sent = json(http.requests[0])
        XCTAssertEqual(sent["AudioStreamIndex"] as? Int, 1)
        XCTAssertNotNil((sent["DeviceProfile"] as? [String: Any])?["DirectPlayProfiles"])
        assertNoToken(http)
    }

    func testAPlayerOfStreamsIsOfferedSmallerConvertedOnesToFallBackOn() async throws {
        // The stand-in answers both askings alike, but for the address, which says what was asked.
        let http = server([
            "POST /Items/\(Made.movieUuid)/PlaybackInfo": (
                200,
                """
                {"PlaySessionId":"play1","MediaSources":[{"Id":"src1","Container":"mkv","SupportsDirectPlay":false,
                 "TranscodingUrl":"/videos/x/master.m3u8?VideoBitrate=12000000&MaxWidth=1920&ApiKey=made-up-token",
                 "TranscodingSubProtocol":"hls"}]}
                """,
            )
        ])
        let streams = try content(
            await library(http, capabilities: .browser(MadeBrowser.chrome))
                .possibleStreams(
                    itemId: Made.movieUuid,
                    versionId: "src1",
                    audioId: nil,
                    subtitleId: nil,
                )
        )
        let file = streams.filter { $0.method == .directPlay }
        XCTAssertEqual(file.count, 1)
        let asked = http.requests.filter { $0.url.contains("/PlaybackInfo") }
        // Three askings at once, in any order: as it is, repackaged, and encoded anew. Here the
        // first answer has the server's stream, so the repackaged one isn't waited for: it is
        // cancelled when the streams are returned, and may not have been sent by then.
        XCTAssertEqual(asked.filter { json($0)["EnableDirectPlay"] as? Bool != false }.count, 1)
        XCTAssertTrue((2...3).contains(asked.count), "\(asked.count) askings")
        let anew = asked.filter { json($0)["AllowVideoStreamCopy"] as? Bool == false }
        XCTAssertEqual(anew.count, 1)
        XCTAssertEqual(json(anew[0])["EnableDirectPlay"] as? Bool, false)
        assertNoToken(http)
    }

    func testASmallerStreamIsTheSameAddressAskingForLess() {
        XCTAssertEqual(
            withPicture(
                "https://media.example/v/master.m3u8?a=1&VideoBitrate=12000000&MaxWidth=1920",
                bitrate: 4_000_000,
                width: 1280,
                height: 720,
            ),
            "https://media.example/v/master.m3u8?a=1&VideoBitrate=4000000&MaxWidth=1280&MaxHeight=720",
        )
        XCTAssertNil(
            withPicture(
                "https://media.example/v/master.m3u8?a=1",
                bitrate: 4_000_000,
                width: 1280,
                height: 720,
            )
        )
        XCTAssertNil(
            withPicture(
                "https://media.example/v/master.m3u8",
                bitrate: 4_000_000,
                width: 1280,
                height: 720,
            )
        )
    }

    func testEachSmallerStreamHasAPlaySessionOfItsOwn() {
        XCTAssertEqual(
            withSession("https://media.example/m.m3u8?a=1&PlaySessionId=one&b=2", "one-720"),
            "https://media.example/m.m3u8?a=1&PlaySessionId=one-720&b=2",
        )
        XCTAssertEqual(
            withSession("https://media.example/m.m3u8", "one-720"),
            "https://media.example/m.m3u8",
        )
    }

    func testTheSpeedIsAskedForSignedInAndKept() async throws {
        let http = server([
            "GET /Playback/BitrateTest": (200, String(repeating: "x", count: 1000))
        ])
        let api = library(http, capabilities: .browser(MadeBrowser.chrome))
        let first = await api.downloadSpeed()
        let again = await api.downloadSpeed()
        XCTAssertNotNil(first)
        XCTAssertEqual(first, again)
        let tests = http.requests.filter {
            $0.url.hasPrefix("\(Made.address)/Playback/BitrateTest?Size=")
        }
        XCTAssertTrue(tests[0].headers["Authorization"]!.contains(Made.token))
        XCTAssertLessThanOrEqual(tests.count, 2, "one measuring, of one or two downloads")
    }

    func testABrowserAsksForNoMoreThanTheNetworkCarries() async throws {
        let answer = (
            200,
            """
            {"PlaySessionId":"play1","MediaSources":[{"Id":"src1","Container":"mp4","SupportsDirectPlay":true}]}
            """,
        )
        for inNetwork in [true, false] {
            let http = server([
                "POST /Items/\(Made.movieUuid)/PlaybackInfo": answer,
                "GET /System/Endpoint": (200, "{\"IsInNetwork\":\(inNetwork)}"),
                "GET /Playback/BitrateTest": (200, String(repeating: "x", count: 1000)),
            ])
            let api = library(http, capabilities: .browser(MadeBrowser.chrome))
            // Measured once and kept: the same number is asked for below.
            let measured = await api.downloadSpeed()
            XCTAssertEqual(measured == nil, inNetwork, "not measured on the server's own network")
            let streams = try content(
                await api.possibleStreams(
                    itemId: Made.movieUuid,
                    versionId: "src1",
                    audioId: nil,
                    subtitleId: nil,
                )
            )
            XCTAssertEqual(streams.first?.method, .directPlay)
            let asked = http.requests.first { $0.url.contains("/PlaybackInfo") }!
            XCTAssertEqual(
                json(asked)["MaxStreamingBitrate"] as? Int,
                inNetwork ? 140_000_000 : measured! / 10 * 7,
            )
        }
    }

    func testEndingAConversionNamesThisDeviceAndTheSession() async {
        let http = server(["DELETE /Videos/ActiveEncodings": (204, "")])
        await library(http).endConversion(playSessionId: "one-720")
        XCTAssertEqual(http.requests.map(\.method), ["DELETE"])
        XCTAssertEqual(
            http.requests[0].url,
            "\(Made.address)/Videos/ActiveEncodings?deviceId=device-1&playSessionId=one-720",
        )
        XCTAssertLessThanOrEqual(http.requests[0].callTimeout ?? 99, 1, "not waited for longer")
        assertNoToken(http)
    }

    func testPlaybackReports() async throws {
        let http = server([
            "POST /Sessions/Playing": (204, ""), "POST /Sessions/Playing/Progress": (204, ""),
            "POST /Sessions/Playing/Stopped": (204, ""),
        ])
        let stream = PlaybackStream(
            method: .directPlay,
            format: .file,
            url: "",
            playSessionId: "play1",
        )
        for event in [PlaybackEvent.started, .progress, .stopped] {
            let report = PlaybackReport(
                itemId: Made.movieUuid,
                event: event,
                position: .seconds(2),
                duration: nil,
                paused: false,
                stream: stream,
                versionId: "src1",
                audioId: "1",
                subtitleId: nil,
            )
            try content(await library(http).reportPlayback(report: report))
        }
        XCTAssertEqual(json(http.requests[0])["PositionTicks"] as? Int, 20_000_000)
        XCTAssertEqual(json(http.requests[0])["SubtitleStreamIndex"] as? Int, -1)
        XCTAssertEqual(json(http.requests[1])["PlayMethod"] as? String, "DirectPlay")
        XCTAssertEqual(json(http.requests[2])["Failed"] as? Bool, false)
        assertNoToken(http)
    }
}
