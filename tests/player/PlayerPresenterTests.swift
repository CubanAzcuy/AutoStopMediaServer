import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import FeatureShellFakes
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeaturePlayerImpl

private let direct = PlaybackStream(
    method: .directPlay,
    format: .file,
    url: "http://den.media.example/direct",
    headers: ["Authorization": "made-up"],
)
private let transcode = PlaybackStream(
    method: .transcode,
    format: .hls,
    url: "http://den.media.example/transcode",
)
private let mainVersion = MediaVersion(
    id: "v1",
    name: "1080p",
    audio: [
        AudioTrack(id: "1", language: "eng", isDefault: true),
        AudioTrack(id: "2", language: "jpn"),
    ],
)

private func film(_ change: (inout MediaItem) -> Void = { _ in }) -> MediaItem {
    var item = MediaItem(
        id: "m1",
        name: "Akira",
        year: 1988,
        type: .movie,
        libraryId: nil,
        versions: [mainVersion],
    )
    change(&item)
    return item
}

private func episode(_ id: String, runtime: Duration? = nil) -> MediaItem {
    MediaItem(
        id: id,
        name: "Episode \(id)",
        year: nil,
        type: .episode,
        libraryId: nil,
        seriesId: "s1",
        versions: [mainVersion],
        runtime: runtime,
    )
}

private let quick = PlayerTimings(
    afterEnd: .milliseconds(300),
    controlsFor: .milliseconds(300),
    noticeFor: .milliseconds(300),
    reportEvery: .milliseconds(200),
    readyPoll: .milliseconds(10),
)
/// Nothing happens by itself while a test looks.
private let still = PlayerTimings(
    afterEnd: .seconds(60),
    controlsFor: .seconds(60),
    noticeFor: .seconds(60),
    reportEvery: .seconds(60),
    readyPoll: .milliseconds(10),
)

@MainActor
final class PlayerPresenterTests: XCTestCase {
    private let engines = FakeEngines()
    private let endings = FakeEndings()
    private let endingEmails = FakeEndingEmails()
    private let signInManager = FakeSignInManager(ownerGraph())

    private func repository(
        _ item: MediaItem = film(),
        streams: ApiResult<[PlaybackStream]> = .content([direct, transcode]),
        next: MediaItem? = nil,
        previous: MediaItem? = nil,
    ) -> PlayerRepository {
        PlayerRepository(item: item, streams: streams, next: next, previous: previous)
    }

    private func open(
        _ repository: PlayerRepository,
        clock: FakeWatchClock = FakeWatchClock(),
        timings: PlayerTimings = still,
        key: TitlePlayer = TitlePlayer(
            itemId: "m1",
            startMs: 5_000,
            versionId: "v1",
            audioId: "1",
            fromDetails: true,
        ),
    )
        -> PresenterTester<PlayerPresenter>
    {
        let providers = PlayerProviders(
            SessionLibrary(repository: repository, watchClock: clock, endingReports: endings)
        )
        let launch = PlayerLaunch(key: key, engines: engines)
        let signIn = signInManager
        let emails = endingEmails
        return PresenterTester {
            PlayerPresenter(
                launch: launch,
                signInManager: signIn,
                libraryProviders: providers,
                endingReportEmails: emails,
                timings: timings,
            )
        }
    }

    /// Open and playing.
    private func playing(_ screen: PresenterTester<PlayerPresenter>) async throws {
        try await screen.state { $0.nowPlaying != nil }
        try await screen.settle(until: { engines.made.last?.opened.isEmpty == false })
    }

    private var engine: FakeEngine { engines.made.last! }

    private func now(_ screen: PresenterTester<PlayerPresenter>) -> NowPlaying {
        screen.current.nowPlaying!
    }

    /// Sends the event and pauses; where the test asserts what the event changes, `changed` says
    /// what to wait for first.
    private func send(
        _ screen: PresenterTester<PlayerPresenter>,
        _ event: PlayerEvent,
        until changed: () -> Bool = { true },
    ) async throws {
        screen.send(event)
        try await screen.settle(until: changed)
    }

    func testPlaysTheBestStreamFromWhereTheRouteSays() async throws {
        let screen = open(repository())
        try await playing(screen)
        XCTAssertEqual(now(screen).title, "Akira")
        XCTAssertEqual(
            now(screen).streamOptions.map(\.label),
            ["Direct play", "Transcode (server)"],
        )
        XCTAssertEqual(engine.opened.map(\.url), [direct.url])
        XCTAssertEqual(engine.opened.first?.startPositionMs, 5_000)
        XCTAssertEqual(engine.opened.first?.headers, direct.headers)
        XCTAssertEqual(
            engines.options,
            [VideoEngineOptions(mediaSession: true, sessionGoesBack: true)],
        )

        try await send(
            screen,
            .streamSelected(1),
            until: { screen.current.nowPlaying?.stream == transcode },
        )
        XCTAssertEqual(engine.opened.last?.url, transcode.url)
        XCTAssertEqual(engine.opened.last?.isHls, true)
        XCTAssertEqual(now(screen).stream, transcode)
    }

    func testAStreamThatIsLeftHasItsConversionEndedOnceBeforeTheNextOpens() async throws {
        let copy = PlaybackStream(
            method: .directStream,
            format: .hls,
            url: "http://den.media.example/copy",
            playSessionId: "one",
        )
        var converted = PlaybackStream(
            method: .transcode,
            format: .hls,
            url: "http://den.media.example/converted",
            playSessionId: "two",
        )
        converted.converted = true
        let library = repository(streams: .content([copy, converted]))
        // How many streams had been opened at each ending.
        var openedWhenEnded: [Int] = []
        library.onEnd = { openedWhenEnded.append(self.engine.opened.count) }
        let screen = open(library)
        try await playing(screen)
        XCTAssertEqual(library.ended, [])

        try await send(
            screen,
            .streamSelected(1),
            until: { self.engine.opened.last?.url == converted.url },
        )
        XCTAssertEqual(library.ended, ["one"])
        XCTAssertEqual(openedWhenEnded, [1], "before the next one is opened")

        // Leaving.
        screen.cover()
        try await waitUntil { library.ended.count == 2 }
        XCTAssertEqual(library.ended, ["one", "two"])
    }

    func testAfterStepsDownForTheNetworkRoomStepsBackUpWithoutAPause() async throws {
        var p1080 = PlaybackStream(
            method: .transcode,
            format: .hls,
            url: "http://den.media.example/1080",
            playSessionId: "a",
        )
        p1080.converted = true
        p1080.height = 1080
        var p720 = PlaybackStream(
            method: .transcode,
            format: .hls,
            url: "http://den.media.example/720",
            playSessionId: "b",
        )
        p720.converted = true
        p720.height = 720
        let library = repository(streams: .content([direct, p1080, p720]))
        let screen = open(library)
        try await playing(screen)

        try await send(
            screen,
            .streamTrouble(.network),
            until: { self.engine.opened.last?.url == p1080.url },
        )
        try await send(
            screen,
            .streamTrouble(.network),
            until: { self.engine.opened.last?.url == p720.url },
        )
        XCTAssertEqual(library.ended, ["a"])
        // Too little room: it stays.
        try await send(screen, .streamRoom(11_000_000))
        XCTAssertEqual(engine.switched, [])

        engine.positionMs = 600_000
        try await send(screen, .streamRoom(12_000_000), until: { self.engine.switched.count == 1 })
        XCTAssertEqual(engine.switched.map(\.url), [p1080.url])
        XCTAssertEqual(engine.switched.first?.startPositionMs, 600_000)
        XCTAssertEqual(engine.opened.count, 3, "gone over to, not opened")
        XCTAssertEqual(
            library.ended,
            ["a"],
            "the stream left still plays until the new one is ready",
        )
        XCTAssertEqual(now(screen).stream, p1080)

        // Never above where it was before the network: the file itself came first, but its bitrate
        // isn't known.
        try await send(screen, .streamRoom(900_000_000))
        XCTAssertEqual(engine.switched.count, 1)
        XCTAssertEqual(engine.opened.count, 3)
    }

    func testOpenedWithoutPicksUsesTheAccountsLastOnes() async throws {
        let library = repository()
        library.choices["m1"] = ItemChoice(
            versionId: "v1",
            audioId: "2",
            audioLanguage: "jpn",
            subtitleId: nil,
            subtitleLanguage: nil,
        )
        let screen = open(library, key: TitlePlayer(itemId: "m1", startMs: 0))
        try await playing(screen)
        XCTAssertEqual(library.asked.map(\.audioId), ["2"])
        XCTAssertEqual(now(screen).settings.audio?.selectedId, "2")
    }

    func testAnotherTrackStaysOnTheSameKindOfStreamAndIsRemembered() async throws {
        let library = repository()
        let screen = open(library)
        try await playing(screen)
        try await send(
            screen,
            .streamSelected(1),
            until: { screen.current.nowPlaying?.stream == transcode },
        )
        try await send(
            screen,
            .optionPicked(.audio, "2"),
            until: {
                screen.current.nowPlaying?.settings.audio?.selectedId == "2"
                    && library.choices["m1"]?.audioId == "2"
            },
        )
        XCTAssertEqual(now(screen).stream, transcode)
        XCTAssertEqual(now(screen).settings.audio?.selectedId, "2")
        XCTAssertEqual(library.choices["m1"]?.audioId, "2")
    }

    func testTheStatsAreOpenedAndClosedAndStayOpenForTheNextVideo() async throws {
        StatsMemory.visit.open = false
        let screen = open(repository())
        try await playing(screen)
        XCTAssertNil(now(screen).stats)
        try await send(
            screen,
            .statsShown(true),
            until: { screen.current.nowPlaying?.stats != nil },
        )
        XCTAssertTrue(StatsMemory.visit.open)
        try await send(
            screen,
            .statsShown(false),
            until: { screen.current.nowPlaying?.stats == nil },
        )
        XCTAssertFalse(StatsMemory.visit.open)
    }

    func testNoStreamsSaysWhy() async throws {
        let screen = open(repository(streams: .content([])))
        let state = try await screen.state { $0.error != nil }
        XCTAssertEqual(state.error, "The server has no way to play this here")
        XCTAssertNil(state.nowPlaying)
        XCTAssertNil(state.loadingMessage)
    }

    func testLeavingTheScreenClosesThePlayerAndComingBackCarriesOnFromThere() async throws {
        let screen = open(repository())
        try await playing(screen)
        engine.positionMs = 90_000
        screen.cover()
        try await screen.settle(until: { engines.made[0].released })
        XCTAssertTrue(engines.made[0].released)

        screen.show()
        try await screen.settle(until: {
            engines.made.count == 2 && !engine.opened.isEmpty
                && screen.current.nowPlaying?.player.controller.engine === engine
        })
        XCTAssertEqual(engines.made.count, 2)
        XCTAssertEqual(engine.opened.map(\.startPositionMs), [90_000])
        XCTAssertTrue(now(screen).player.controller.engine === engine)
    }

    func testAHiddenWindowKeepsThePlayerWhereTheEnginesSaySo() async throws {
        engines.keepsPlayingWhileHidden = true
        let screen = open(repository())
        try await playing(screen)
        engine.positionMs = 90_000
        screen.cover()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(engines.made[0].released)
        XCTAssertEqual(engines.made.count, 1)

        screen.show()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(engines.made.count, 1)
        XCTAssertTrue(now(screen).player.controller.engine === engines.made[0])
    }

    func testPausedWhenLeftComesBackPaused() async throws {
        let screen = open(repository())
        try await playing(screen)
        engine.pause()
        engine.positionMs = 90_000
        screen.cover()
        try await screen.settle(until: { engines.made[0].released })
        screen.show()
        try await screen.settle(until: { engines.made.count == 2 && engine.pausedAtOpen == [true] })
        XCTAssertEqual(engine.pausedAtOpen, [true])
        XCTAssertEqual(engine.opened.map(\.startPositionMs), [90_000])
    }

    func testTheEndLeavesOnceThePanelIsClosed() async throws {
        let screen = open(
            repository(),
            timings: quick,
            key: TitlePlayer(itemId: "m1", startMs: 0, versionId: "v1"),
        )
        try await playing(screen)
        try await send(screen, .optionsShown(true))
        try await send(screen, .ended, until: { screen.current.nowPlaying?.ended == true })
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        XCTAssertTrue(now(screen).ended)

        screen.send(.optionsShown(false))
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        try await Task.sleep(for: .milliseconds(500))
        try await waitUntil { screen.navigator.calls.count == 2 }
        XCTAssertEqual(
            screen.navigator.calls,
            [.back, .push(AnyNavKey(TitleDetails(itemId: "m1")))],
        )
    }

    func testPreviousGoesToTheEpisodeBefore() async throws {
        let screen = open(
            repository(episode("e2"), previous: episode("e1")),
            key: TitlePlayer(itemId: "e2", startMs: 0),
        )
        try await playing(screen)
        XCTAssertTrue(now(screen).hasPreviousEpisode)
        try await send(screen, .previousEpisode, until: { screen.navigator.calls.count == 2 })
        XCTAssertEqual(
            screen.navigator.calls,
            [.back, .push(AnyNavKey(TitlePlayer(itemId: "e1", startMs: 0)))],
        )
    }

    func testReportsWhereItIsWhileShownAndStopsWithTheScreen() async throws {
        let library = repository()
        let screen = open(library, timings: quick)
        try await screen.state { $0.nowPlaying != nil }
        try await waitUntil { !library.reports.isEmpty }
        XCTAssertEqual(library.reports.map(\.event), [.started])

        try await waitUntil { library.reports.count >= 2 }
        XCTAssertEqual(library.reports.map(\.event), [.started, .progress])

        engine.positionMs = 90_000
        screen.cover()
        try await screen.settle(until: { library.reports.last?.event == .stopped })
        XCTAssertEqual(library.reports.last?.event, .stopped)
        XCTAssertEqual(library.reports.last?.position, .seconds(90))

        let count = library.reports.count
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(library.reports.count, count)
    }

    func testAnotherStreamEndsTheFirstSessionBeforeStartingItsOwn() async throws {
        let library = repository()
        let screen = open(library)
        try await playing(screen)
        try await send(screen, .streamSelected(1), until: { library.reports.count == 3 })
        XCTAssertEqual(library.reports.map(\.event), [.started, .stopped, .started])
        XCTAssertEqual(library.reports.map(\.stream), [direct, direct, transcode])
    }

    func testAnotherTrackInADirectlyPlayedFileDoesNotReload() async throws {
        let library = repository()
        let screen = open(library)
        try await playing(screen)
        try await send(
            screen,
            .optionPicked(.audio, "2"),
            until: { library.reports.last?.audioId == "2" },
        )
        XCTAssertEqual(engine.opened.map(\.url), [direct.url])
        XCTAssertEqual(now(screen).audioPosition, 1)
        XCTAssertEqual(library.reports.last?.event, .progress)
        XCTAssertEqual(library.reports.last?.audioId, "2")
    }

    func testAFailedSwitchKeepsPlayingAndSaysSoForAWhile() async throws {
        let library = repository()
        let screen = open(
            library,
            timings: PlayerTimings(noticeFor: .milliseconds(600), readyPoll: .milliseconds(10)),
        )
        try await playing(screen)
        try await send(
            screen,
            .streamSelected(1),
            until: { screen.current.nowPlaying?.stream == transcode },
        )
        library.streamsAnswer = .error(.serverError(status: 500))
        try await send(
            screen,
            .optionPicked(.audio, "2"),
            until: { screen.current.nowPlaying?.notice != nil },
        )
        XCTAssertNil(screen.current.error)
        XCTAssertEqual(now(screen).stream, transcode)
        XCTAssertEqual(now(screen).settings.audio?.selectedId, "1")
        XCTAssertEqual(library.choices["m1"]?.audioId, "1")
        XCTAssertEqual(now(screen).notice?.hasPrefix("Couldn't switch audio: "), true)

        try await waitUntil { screen.current.nowPlaying?.notice == nil }
        XCTAssertNil(now(screen).notice)
    }

    func testAStreamThatFailsSaysWhyAndCanBeRetried() async throws {
        let library = repository()
        let screen = open(library)
        try await playing(screen)
        engine.positionMs = 30_000
        try await send(
            screen,
            .playbackFailed("ERROR_CODE_IO_NETWORK_CONNECTION_FAILED: http://den.media.example"),
            until: { screen.current.error != nil && library.reports.last?.event == .stopped },
        )
        XCTAssertEqual(screen.current.error, "The server stopped answering")
        XCTAssertTrue(screen.current.canRetry)
        XCTAssertNil(screen.current.nowPlaying)
        XCTAssertEqual(library.reports.last?.event, .stopped)

        try await send(
            screen,
            .retry,
            until: {
                engine.opened.count == 2 && screen.current.error == nil
                    && library.reports.last?.event == .started
            },
        )
        XCTAssertEqual(engine.opened.count, 2)
        XCTAssertEqual(engine.opened.last?.startPositionMs, 30_000)
        XCTAssertNil(screen.current.error)
        XCTAssertEqual(library.reports.last?.event, .started)
    }

    func testSeekingBackFromTheEndStaysInThePlayer() async throws {
        let library = repository()
        let screen = open(library, timings: quick)
        try await playing(screen)
        try await send(screen, .ended, until: { library.reports.last?.event == .stopped })
        XCTAssertEqual(library.reports.last?.event, .stopped)
        try await send(screen, .replaying)
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        XCTAssertFalse(now(screen).ended)
    }

    func testTheControlsHideAfterAWhileButNotWhilePaused() async throws {
        let screen = open(repository(), timings: quick)
        try await playing(screen)
        screen.send(.showControls(.all))
        try await waitUntil { screen.current.nowPlaying?.controls == .all }
        XCTAssertEqual(now(screen).controls, .all)
        try await waitUntil { screen.current.nowPlaying?.controls == .hidden }
        XCTAssertEqual(now(screen).controls, .hidden)

        try await send(screen, .pausedChanged(true))
        try await send(
            screen,
            .showControls(.all),
            until: { screen.current.nowPlaying?.controls == .all },
        )
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(now(screen).controls, .all)
        try await send(
            screen,
            .hideControls,
            until: { screen.current.nowPlaying?.controls == .hidden },
        )
        XCTAssertEqual(now(screen).controls, .hidden)
    }

    func testAMovingMouseHoldsTheControlsAndARestingOneHidesThem() async throws {
        let screen = open(repository(), timings: quick)
        try await playing(screen)
        try await send(
            screen,
            .pointer(.moving),
            until: { screen.current.nowPlaying?.controls == .all },
        )
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(now(screen).controls, .all, "held well past their usual time")
        try await send(
            screen,
            .pointer(.still),
            until: { screen.current.nowPlaying?.controls == .hidden },
        )
        XCTAssertEqual(now(screen).controls, .hidden)

        // A key was used: no longer held, they go after their usual time.
        try await send(
            screen,
            .pointer(.moving),
            until: { screen.current.nowPlaying?.controls == .all },
        )
        screen.send(.pointer(.gone))
        try await waitUntil { screen.current.nowPlaying?.controls == .hidden }
        XCTAssertEqual(now(screen).controls, .hidden)

        // Paused: a resting mouse hides nothing.
        try await send(screen, .pausedChanged(true))
        try await send(
            screen,
            .pointer(.moving),
            until: { screen.current.nowPlaying?.controls == .all },
        )
        screen.send(.pointer(.still))
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(now(screen).controls, .all)
    }

    func testPlayPauseTogglesAndStopsTheTape() async throws {
        let screen = open(repository())
        try await playing(screen)
        try await send(screen, .playPause, until: { !engine.playWhenReady })
        XCTAssertFalse(engine.playWhenReady)
        try await send(screen, .playPause, until: { engine.playWhenReady })
        XCTAssertTrue(engine.playWhenReady)
        try await send(
            screen,
            .tapePressed(.fastForward),
            until: { screen.current.nowPlaying?.scan != nil && engine.speeds.last == 1.5 },
        )
        XCTAssertEqual(now(screen).scan?.label, "▶▶ 1.5×")
        XCTAssertEqual(engine.speeds.last, 1.5)
        try await send(
            screen,
            .playPause,
            until: { screen.current.nowPlaying?.scan == nil && engine.speeds.last == 1 },
        )
        XCTAssertNil(now(screen).scan)
        XCTAssertEqual(engine.speeds.last, 1)
    }

    func testANextEpisodeThatDoesNotFitOnlyLeavesThePlayer() async throws {
        let library = repository(episode("e1"), next: episode("e2", runtime: .seconds(3600)))
        let screen = open(
            library,
            clock: FakeWatchClock(left: .seconds(1800)),
            key: TitlePlayer(itemId: "e1", startMs: 0),
        )
        try await playing(screen)
        XCTAssertFalse(now(screen).hasNextEpisode)
        XCTAssertEqual(
            engines.options,
            [VideoEngineOptions(mediaSession: true, sessionGoesBack: true)],
        )
        try await send(screen, .nextEpisode, until: { !screen.navigator.calls.isEmpty })
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testNoOtherEpisodeOnceTheTimeIsUp() async throws {
        let clock = FakeWatchClock(left: .seconds(1800))
        let library = repository(episode("e1"), next: episode("e2", runtime: .seconds(1200)))
        let screen = open(library, clock: clock, key: TitlePlayer(itemId: "e1", startMs: 0))
        try await playing(screen)
        XCTAssertTrue(now(screen).hasNextEpisode)

        clock.state.value = .ended(.noTimeLeft)
        try await screen.settle(until: { screen.current.nowPlaying?.hasNextEpisode == false })
        XCTAssertFalse(now(screen).hasNextEpisode)  // the title playing carries on
        try await send(screen, .nextEpisode, until: { !screen.navigator.calls.isEmpty })
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testTheSystemsKeysGoBackUntilAChildIsLowOnTime() async throws {
        signInManager.graph.value = childGraph(timed: true)
        let clock = FakeWatchClock(left: .seconds(1800))
        let screen = open(repository(), clock: clock)
        try await playing(screen)
        XCTAssertEqual(
            engines.options,
            [VideoEngineOptions(mediaSession: true, sessionGoesBack: true)],
        )
        XCTAssertEqual(engine.sessionGoesBack.last, true)

        clock.state.value = FakeWatchClock(left: .seconds(120)).state.value
        // The effect that tells the engine runs after the next composition.
        try await screen.settle(until: { engine.sessionGoesBack.last == false })
        XCTAssertEqual(engine.sessionGoesBack.last, false)
    }

    func testAChildLowOnTimeStartsWithKeysThatCannotGoBack() async throws {
        signInManager.graph.value = childGraph(timed: true)
        let screen = open(repository(), clock: FakeWatchClock(left: .seconds(120)))
        try await playing(screen)
        XCTAssertEqual(
            engines.options,
            [VideoEngineOptions(mediaSession: true, sessionGoesBack: false)],
        )
    }

    func testASubtitleFileIsLoadedWithADirectlyPlayedStream() async throws {
        let external = SubtitleTrack(
            id: "3",
            language: "eng",
            codec: "subrip",
            isExternal: true,
            url: "http://den.media.example/Subtitles/3/0/Stream.vtt",
        )
        var withSubtitles = mainVersion
        withSubtitles.subtitles = [external]
        let screen = open(repository(film { $0.versions = [withSubtitles] }))
        try await playing(screen)
        XCTAssertNil(engine.opened.last?.subtitle)

        try await send(
            screen,
            .optionPicked(.subtitles, "3"),
            until: {
                engine.opened.last?.subtitle != nil
                    && screen.current.nowPlaying?.sidecarSubtitle != nil
            },
        )
        let loaded = SidecarSubtitle(
            id: "sidecar-3",
            url: external.url!,
            mimeType: "text/vtt",
            language: "eng",
            label: nil,
        )
        XCTAssertEqual(engine.opened.last?.subtitle, loaded)
        XCTAssertEqual(now(screen).sidecarSubtitle, loaded)
        XCTAssertEqual(now(screen).stream, direct)

        // The server's stream brings its own.
        try await send(
            screen,
            .streamSelected(1),
            until: { engine.opened.last?.url == transcode.url },
        )
        XCTAssertNil(engine.opened.last?.subtitle)
    }

    func testSkipsInARowGoQuicklyAndLettingGoGoesToThePlaceItself() async throws {
        let screen = open(repository())
        try await playing(screen)
        engine.positionMs = 60_000
        try await send(screen, .skip(forward: true), until: { engine.seeks.count == 1 })
        // A keyframe short of where it was asked: the next step still counts from the place asked
        // for.
        engine.positionMs = 62_000
        try await send(screen, .skip(forward: true), until: { engine.seeks.count == 2 })
        try await send(screen, .skipEnded, until: { engine.seeks.count == 3 })
        try await send(screen, .skipEnded)
        XCTAssertEqual(engine.seeks, [70_000, 80_000, 80_000])
        XCTAssertEqual(engine.exact, [false, false, true])
    }

    func testADragOfTheBarAndAChapterGoToThePlaceItself() async throws {
        let screen = open(repository())
        try await playing(screen)
        try await send(screen, .seekTo(300_000), until: { !engine.seeks.isEmpty })
        XCTAssertEqual(engine.seeks, [300_000])
        XCTAssertEqual(engine.exact, [true])
    }

    func testAPictureSubtitleNothingHereDrawsTakesTheServersStream() async throws {
        engines.drawsPictureSubtitles = false
        var withPictures = mainVersion
        withPictures.subtitles = [SubtitleTrack(id: "3", language: "eng", codec: "pgssub")]
        let screen = open(repository(film { $0.versions = [withPictures] }))
        try await playing(screen)
        XCTAssertEqual(now(screen).stream, direct)

        try await send(
            screen,
            .optionPicked(.subtitles, "3"),
            until: { screen.current.nowPlaying?.stream == transcode },
        )
        XCTAssertEqual(now(screen).stream, transcode)
    }

    func testAPictureSubtitleThePlayerDrawsStaysInTheFile() async throws {
        var withPictures = mainVersion
        withPictures.subtitles = [SubtitleTrack(id: "3", language: "eng", codec: "pgssub")]
        let screen = open(repository(film { $0.versions = [withPictures] }))
        try await playing(screen)
        try await send(screen, .optionPicked(.subtitles, "3"))
        XCTAssertEqual(now(screen).stream, direct)
        XCTAssertEqual(engine.opened.count, 1)
    }

    /// A web page: it draws a PGS file's own pictures, and asks the server for nothing to be burned
    /// in.
    private func web() -> MediaItem {
        engines.drawsPictureSubtitles = false
        engines.drawsPgsFiles = true
        engines.sendsLoginWithFiles = false
        var withPictures = mainVersion
        withPictures.subtitles = [
            SubtitleTrack(
                id: "3",
                language: "eng",
                codec: "pgssub",
                picturesUrl: "http://den.media.example/3.pgssub",
            )
        ]
        return film { $0.versions = [withPictures] }
    }

    func testAPgsTrackIsLoadedBesideTheFileAsItIs() async throws {
        let screen = open(repository(web()))
        try await playing(screen)
        try await send(
            screen,
            .optionPicked(.subtitles, "3"),
            until: { engine.opened.last?.subtitle != nil },
        )
        XCTAssertEqual(now(screen).stream.method, .directPlay)
        XCTAssertEqual(engine.opened.last?.subtitle?.url, "http://den.media.example/3.pgssub")
        XCTAssertEqual(engine.opened.last?.subtitle?.mimeType, "application/pgs")
    }

    func testAPgsTrackIsLoadedBesideTheServersStream() async throws {
        let item = web()
        let screen = open(repository(item, streams: .content([transcode])))
        try await playing(screen)
        try await send(
            screen,
            .optionPicked(.subtitles, "3"),
            until: { engine.opened.last?.subtitle != nil },
        )
        XCTAssertEqual(engine.opened.last?.url, transcode.url)
        XCTAssertEqual(engine.opened.last?.subtitle?.url, "http://den.media.example/3.pgssub")
    }

    func testNoPgsFileOverAPictureTheServerPutItInto() async throws {
        let item = web()
        var burned = transcode
        burned.url += "?SubtitleStreamIndex=3&SubtitleMethod=Encode"
        let screen = open(repository(item, streams: .content([burned])))
        try await playing(screen)
        try await send(
            screen,
            .optionPicked(.subtitles, "3"),
            until: { screen.current.nowPlaying?.subtitlesOff == false },
        )
        XCTAssertNil(now(screen).sidecarSubtitle)
        XCTAssertTrue(engine.opened.allSatisfy { $0.subtitle == nil })
    }

    func testABadEndingIsSaved() async throws {
        let screen = open(repository())
        try await playing(screen)
        try await send(
            screen,
            .reportBadEnding(90_000),
            until: { !endings.reported.isEmpty && screen.current.nowPlaying?.notice != nil },
        )
        XCTAssertEqual(endings.reported, ["m1 90000"])
        XCTAssertEqual(endingEmails.asked, 1)
        XCTAssertEqual(now(screen).notice, "Thanks: the ending of Akira is reported")
    }

    func testGoingBackWorksWithPlentyOfTime() async throws {
        let screen = open(repository(), clock: FakeWatchClock(left: .seconds(1800)))
        try await playing(screen)
        engine.positionMs = 90_000
        try await send(screen, .skip(forward: false), until: { engine.positionMs == 80_000 })
        XCTAssertEqual(engine.positionMs, 80_000)
        try await send(
            screen,
            .tapePressed(.rewind),
            until: { screen.current.nowPlaying?.scan != nil },
        )
        XCTAssertEqual(now(screen).scan?.label, "◀◀ 1.5×")
        XCTAssertNil(now(screen).notice)
    }

    func testNoGoingBackWithFiveMinutesLeft() async throws {
        let chaptered = film {
            $0.chapters = [
                Chapter(start: .zero, name: "One"), Chapter(start: .seconds(60), name: "Two"),
            ]
        }
        let screen = open(repository(chaptered), clock: FakeWatchClock(left: .seconds(300)))
        try await playing(screen)
        engine.positionMs = 90_000
        XCTAssertFalse(now(screen).rewindAllowed)

        try await send(screen, .skip(forward: false))
        try await send(screen, .previousChapter)
        try await send(screen, .seekTo(10_000))
        try await send(screen, .tapePressed(.rewind))
        try await send(screen, .ended)
        engine.positionMs = 90_000
        try await send(screen, .playPause, until: { screen.current.nowPlaying?.notice != nil })
        XCTAssertEqual(engine.seeks, [])
        XCTAssertNil(now(screen).scan)
        XCTAssertEqual(now(screen).notice, "Rewind is off: less than 5 minutes left")
    }

    func testNoGoingBackOnceTheTimeIsUp() async throws {
        let clock = FakeWatchClock(left: .seconds(1800))
        let screen = open(
            repository(episode("e2"), previous: episode("e1")),
            clock: clock,
            key: TitlePlayer(itemId: "e2", startMs: 0),
        )
        try await playing(screen)
        clock.state.value = .ended(.noTimeLeft)
        try await screen.settle(until: { screen.current.nowPlaying?.hasPreviousEpisode == false })
        engine.positionMs = 90_000

        XCTAssertFalse(now(screen).hasPreviousEpisode)
        try await send(screen, .previousEpisode)
        try await send(
            screen,
            .skip(forward: false),
            until: { screen.current.nowPlaying?.notice != nil },
        )
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        XCTAssertEqual(engine.positionMs, 90_000)
        XCTAssertEqual(now(screen).notice, "Rewind is off: time's up")
    }

    func testGoingForwardStillWorksWhenRewindIsOff() async throws {
        let screen = open(repository(), clock: FakeWatchClock(left: .seconds(120)))
        try await playing(screen)
        engine.positionMs = 90_000
        try await send(screen, .skip(forward: true), until: { engine.positionMs == 100_000 })
        XCTAssertEqual(engine.positionMs, 100_000)
        try await send(
            screen,
            .tapePressed(.fastForward),
            until: { screen.current.nowPlaying?.scan != nil },
        )
        XCTAssertEqual(now(screen).scan?.label, "▶▶ 1.5×")
        XCTAssertNil(now(screen).notice)
    }

    func testAnUntimedAccountStartsAgainAfterTheEnd() async throws {
        let screen = open(repository())
        try await playing(screen)
        engine.positionMs = 90_000
        try await send(screen, .ended, until: { screen.current.nowPlaying?.ended == true })
        try await send(screen, .playPause, until: { !engine.seeks.isEmpty })
        XCTAssertEqual(engine.seeks, [0])
        XCTAssertTrue(now(screen).rewindAllowed)
        XCTAssertNil(now(screen).notice)
    }

    func testARunningRewindStopsWhenTheTimeGetsLow() async throws {
        let clock = FakeWatchClock(left: .seconds(1800))
        let screen = open(repository(), clock: clock)
        try await playing(screen)
        engine.positionMs = 600_000
        try await send(
            screen,
            .tapePressed(.rewind),
            until: { screen.current.nowPlaying?.scan != nil },
        )
        clock.state.value = .active(minutesLeft: 5)
        try await screen.settle(until: {
            screen.current.nowPlaying?.scan == nil && screen.current.nowPlaying?.notice != nil
        })
        XCTAssertNil(now(screen).scan)
        XCTAssertEqual(now(screen).notice, "Rewind is off: less than 5 minutes left")
    }

    func testSignedOutUnderThePlayerLeaves() async throws {
        let screen = open(repository())
        try await playing(screen)
        signInManager.graph.value = nil
        try await screen.settle(until: { !screen.navigator.calls.isEmpty })
        XCTAssertEqual(screen.navigator.calls, [.back])
    }
}
