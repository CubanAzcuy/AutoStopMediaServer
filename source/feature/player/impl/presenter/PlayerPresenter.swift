import CoreNavigation
import CorePresenter
import CoreUILogic
import DataEmailApi
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// The player: loads the item (title, versions and their tracks) and the ways the server can stream the picked version. Keeps the picks
/// (version, audio, subtitles, which stream); changing one asks the server again. Playback itself is the video player's (the
/// `PlaybackController`).
///
/// It also tells the server where playback is, for as long as the screen shows (see `PlaybackReporter`), hides the controls, and keeps a
/// timed account from moving on to an episode it has no time for, or from going back once it's low on time (`TimeGrace.canRewind`).
@Instantiable
public struct PlayerPresenter: Presenter, Instantiable {
    @Forwarded private let launch: PlayerLaunch
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders
    /// Sends the "bad ending" reports.
    @Received private let endingReportEmails: any EndingReportEmails
    private let phrases: any LoadingPhrases
    private let timings: PlayerTimings

    public init(launch: PlayerLaunch, signInManager: any SignInManager, libraryProviders: any LibraryProviders,
                endingReportEmails: any EndingReportEmails, phrases: any LoadingPhrases = DefaultLoadingPhrases(), timings: PlayerTimings = PlayerTimings()) {
        self.launch = launch
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.endingReportEmails = endingReportEmails
        self.phrases = phrases
        self.timings = timings
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<PlayerState, PlayerEvent> {
        // The session it was opened in: the player is that account's to the end.
        // In a box: a kept nil would be taken for "not made yet".
        let opened = rememberRetained { OpenedSession(graph: signInManager.signedIn) }
        guard let graph = opened.graph else {
            StartedEffect(0) { navigator.back() }
            return Screen(PlayerState(), rememberEventSink { (_: PlayerEvent) in })
        }
        return playing(graph, navigator: navigator)
    }

    @Composable
    private func playing(_ graph: SessionGraph, navigator: any Navigator) -> Screen<PlayerState, PlayerEvent> {
        let opened = launch.key
        let session = libraryProviders.library(for: graph)
        let active = graph.active
        // Each in a statement of its own: what is kept is found by the statement that asks for it.
        let kept = rememberRetained { mutableStateOf(Kept()) }
        let asking = rememberRetained { mutableStateOf(Asking?.none) }
        let ended = rememberRetained { mutableStateOf(false) }
        let optionsOpen = rememberRetained { mutableStateOf(false) }
        let notice = rememberRetained { mutableStateOf(String?.none) }
        let failure = rememberRetained { mutableStateOf(String?.none) }
        let controls = rememberRetained { mutableStateOf(Controls()) }
        let startMs = rememberRetained { mutableStateOf(opened.startMs) }
        let paused = rememberRetained { mutableStateOf(false) }
        let held = PlayerKept(kept: kept, asking: asking, ended: ended, optionsOpen: optionsOpen, notice: notice, failure: failure,
                              controls: controls, startMs: startMs, paused: paused)
        let controller = remember { mutableStateOf(PlaybackController?.none) }
        let scan = controller.value?.scan
        let watching = remember { mutableStateOf(session.watchClock.session) }
        let watchSession = watching.value
        let rewindAllowed = TimeGrace.canRewind(watchSession)
        let tracks = rememberTrackPicks()
        let reporter = rememberRetained { PlaybackReporter(library: session.repository) }
        let loader = LoadPlayback(library: session.repository)

        StartedEffect(0) {
            for await now in session.watchClock.observeSession() {
                guard !Task.isCancelled else { return }
                watching.value = now
            }
        }
        // Signed out under the player (the server rejected the token): there is nothing to play it with.
        StartedEffect(1) {
            for await now in signInManager.observeSignedIn() {
                guard !Task.isCancelled else { return }
                if now !== graph { navigator.back() }
            }
        }
        StartedOnceEffect {
            await load(opened, loader: loader, held: held, tracks: tracks, kind: active.kind)
        }
        // The video player holds a decoder: made while the screen shows, closed when it goes, after the server has been told where it
        // stopped. The system's keys go back only while the app's own rule lets a timed account rewind (`TimeGrace.canRewind`).
        LifecycleStartEffect(2) {
            let options = VideoEngineOptions(sessionGoesBack: TimeGrace.canRewind(session.watchClock.session))
            let made = PlaybackController(engine: launch.engines.makeEngine(options: options))
            controller.value = made
            return {
                let position = made.positionMs
                if held.kept.value.streams.playing != nil {
                    held.startMs.value = position
                    // Rewinding pauses the player, but that isn't the viewer pausing.
                    held.paused.value = made.scan == nil && !made.engine.playWhenReady
                }
                reporter.stop(position: .milliseconds(position))
                session.watchClock.stopped()
                held.failure.value = nil
                controller.value = nil
                made.close()
            }
        }
        // The picked stream plays (another one switches, keeping the place).
        // A subtitle file picked for a directly played stream is loaded with it.
        let shownItem = held.kept.value.item
        let shownStream = held.kept.value.streams.playing
        let sidecar = sidecarOf(shownItem, held.kept.value.streams)
        LaunchedEffect(AnyHashable([AnyHashable(controller.value.map { ObjectIdentifier($0) }), AnyHashable(shownStream),
                                    AnyHashable(shownItem), AnyHashable(sidecar)])) { _ in
            let kept = held.kept.value
            if let made = controller.value, let playing = kept.streams.playing, let title = kept.item {
                reporter.switching(to: playing, position: .milliseconds(made.positionMs))
                made.play(playing, startMs: held.startMs.value, title: title.name, startPaused: held.paused.value,
                          subtitle: sidecarOf(title, kept.streams))
            }
        }
        // Low on time: the system's keys stop going back too; with more time they may again.
        LaunchedEffect(AnyHashable([AnyHashable(rewindAllowed), AnyHashable(controller.value.map { ObjectIdentifier($0) })])) { _ in
            controller.value?.engine.setSessionGoesBack(rewindAllowed)
        }
        // A tape still rewinding when the time gets low stops, and it plays on.
        LaunchedEffect(AnyHashable([AnyHashable(rewindAllowed), AnyHashable(scan)])) { _ in
            if !rewindAllowed && scan?.direction == .rewind {
                controller.value?.playNormally()
                held.notice.value = rewindOffText(session.watchClock.session)
                held.controls.value = shownForNotice(held.controls.value)
            }
        }
        // Where it is, for the server's resume point and the watch clock: once the stream is ready, then every `reportEvery`. Not after
        // the end or an error.
        // Taken as composed, as the key is: the task runs a little later, when a value may already belong to the next key.
        let shownController = controller.value
        let reportable = shownStream != nil && held.failure.value == nil && !held.ended.value
        let reportKey = AnyHashable([AnyHashable(shownController.map { ObjectIdentifier($0) }), AnyHashable(shownStream),
                                     AnyHashable(held.failure.value), AnyHashable(held.ended.value)])
        StartedEffect(reportKey) {
            guard let made = shownController, reportable else { return }
            while made.engine.status != .playing && made.engine.status != .paused {
                do { try await Task.sleep(for: timings.readyPoll) } catch { return }
            }
            while !Task.isCancelled {
                if let report = reportOf(held.kept.value, made) { reporter.playing(report) }
                do { try await Task.sleep(for: timings.reportEvery) } catch { return }
            }
        }
        WhileSetEffect(held.asking.value) { request in
            await ask(request, loader: loader, held: held, tracks: tracks, kind: active.kind)
        }
        WhileSetEffect(held.notice.value) { _ in
            do { try await Task.sleep(for: timings.noticeFor) } catch { return }
            held.notice.value = nil
        }
        let hideKey = AnyHashable([AnyHashable(held.controls.value), AnyHashable(held.paused.value), AnyHashable(held.optionsOpen.value),
                                   AnyHashable(held.ended.value)])
        StartedEffect(hideKey) {
            if held.controls.value.shown != .hidden && !held.paused.value && !held.optionsOpen.value && !held.ended.value {
                do { try await Task.sleep(for: timings.controlsFor) } catch { return }
                held.controls.value.shown = .hidden
            }
        }
        StartedEffect(AnyHashable([held.ended.value, held.optionsOpen.value])) {
            if held.ended.value && !held.optionsOpen.value {
                do { try await Task.sleep(for: timings.afterEnd) } catch { return }
                let page = held.kept.value.item.flatMap { pageAfter($0, opened: opened, active: active) }
                navigator.back()
                if let page { navigator.push(page) }
            }
        }

        let eventSink = rememberEventSink { (event: PlayerEvent) in
            let player = controller.value
            // Every way of going back is refused here once it's off; the rest is handled as usual.
            if goesBack(event, held: held, positionMs: player?.positionMs ?? 0) && !TimeGrace.canRewind(session.watchClock.session) {
                held.notice.value = rewindOffText(session.watchClock.session)
                held.controls.value = shownForNotice(held.controls.value)
                return
            }
            let kept = held.kept.value
            switch event {
            case .streamSelected(let index):
                if kept.streams.offered.indices.contains(index) {
                    held.failure.value = nil
                    held.kept.value.streams.selected = index
                }
            case .optionPicked(let setting, let id):
                if let title = kept.item {
                    tracks.pick(title, setting, id, library: session.repository)
                    let picks = tracks.picks
                    if picks != kept.streams.picks {
                        // A directly played file has every track: another one needs no new stream.
                        let switched = switchesInPlace(title, setting, picks, kept.streams, kind: active.kind)
                        if switched {
                            held.kept.value.streams.picks = picks
                            if let player, let now = reportOf(held.kept.value, player) { reporter.changed(now) }
                        }
                        held.asking.value = Asking(picks: picks, setting: setting, switched: switched)
                    } else if held.asking.value?.switched == false {
                        // Back to what's playing before the answer came.
                        held.asking.value = nil
                    }
                }
            case .pausedChanged(let paused):
                held.paused.value = paused
                if let player { reporter.paused(position: .milliseconds(player.positionMs), paused: paused) }
            // Swaps this player for the episode's (BACK still goes to where the first one started). Without time for it, only leaves: the
            // screen underneath says the time's up.
            case .nextEpisode, .previousEpisode:
                if let episode = event == .nextEpisode ? kept.neighbours.next : kept.neighbours.previous {
                    let allowed = mayPlay(episode, clock: session.watchClock)
                    navigator.back()
                    if allowed { navigator.push(playerFor(episode, opened: opened)) }
                }
            case .tapePressed(let direction): player?.tapePressed(direction)
            case .skip(let forward): player?.skip(forward: forward)
            case .skipEnded: player?.endSkipping()
            case .seekTo(let positionMs): player?.seek(toMs: positionMs)
            case .previousChapter: player?.seekToPreviousChapter(chapterStartsOf(kept.item))
            case .nextChapter: player?.seekToNextChapter(chapterStartsOf(kept.item))
            case .playPause:
                if player?.scan != nil { player?.playNormally() } else if held.ended.value { player?.playAgain() } else { player?.togglePlayPause() }
            case .ended:
                if !held.ended.value {
                    // A tape stops at its end.
                    player?.playNormally()
                    held.ended.value = true
                    held.controls.value = Controls(shown: .all, presses: held.controls.value.presses + 1)
                    if let player { reporter.stop(position: .milliseconds(player.positionMs)) }
                    session.watchClock.stopped()
                }
            case .replaying: held.ended.value = false
            case .playbackFailed(let error):
                held.failure.value = failureText(error)
                if let player { reporter.stop(position: .milliseconds(player.positionMs)) }
                session.watchClock.stopped()
            case .retry:
                if held.failure.value != nil {
                    held.failure.value = nil
                    held.paused.value = false
                    player?.retry()
                }
            case .showControls(let shown): held.controls.value = Controls(shown: shown, presses: held.controls.value.presses + 1)
            case .hideControls: held.controls.value.shown = .hidden
            case .optionsShown(let open): held.optionsOpen.value = open
            case .reportBadEnding(let positionMs):
                if let title = kept.item {
                    // Saved even if the screen goes; the email follows in the background.
                    session.endingReports.report(item: title, positionMs: positionMs, onSaved: { endingReportEmails.sendUnsent() })
                    held.notice.value = "Thanks: the ending of \(title.name) is reported"
                }
            }
        }

        let shownKept = held.kept.value
        let error = held.failure.value ?? shownKept.error
        var nowPlaying: NowPlaying?
        // Ready once there's something to play: the item, and at least one stream.
        if let item = shownKept.item, let playing = shownKept.streams.playing, let player = controller.value, held.failure.value == nil {
            var shown = nowPlayingOf(item, shownKept.streams, playing, tracks.picks, player, held.startMs.value, kind: active.kind)
            shown.hasNextEpisode = shownKept.neighbours.next.map { mayPlay($0, clock: session.watchClock, session: watchSession) } == true
            shown.hasPreviousEpisode = rewindAllowed
                && shownKept.neighbours.previous.map { mayPlay($0, clock: session.watchClock, session: watchSession) } == true
            shown.rewindAllowed = rewindAllowed
            shown.scan = scan
            shown.ended = held.ended.value
            shown.notice = held.notice.value
            shown.controls = held.controls.value.shown
            nowPlaying = shown
        }
        let loading = shownKept.item == nil && error == nil
        return Screen(PlayerState(loadingMessage: loading ? phrases.message(.playback, accent: active.kind == .plex ? .plex : .jellyfin) : nil,
                                  error: error, nowPlaying: nowPlaying, canRetry: held.failure.value != nil),
                      eventSink)
    }

    @MainActor
    private func load(_ opened: TitlePlayer, loader: LoadPlayback, held: PlayerKept, tracks: TrackPicks, kind: ServerKind) async {
        let loaded = await loader(opened)
        guard !Task.isCancelled else { return }
        switch loaded {
        case .error(let error): held.kept.value.error = error.message
        case .content(let playback):
            tracks.start(playback.picks)
            var kept = held.kept.value
            kept.item = playback.item
            kept.error = problemOf(playback.streams)
            kept.streams = streamsOf(playback.streams, playback.item, playback.picks, kind: kind)
            held.kept.value = kept
            let neighbours = await loader.neighbours(playback.item)
            guard !Task.isCancelled else { return }
            held.kept.value.neighbours = neighbours
        }
    }

    /// Asks the server for the streams of new picks.
    @MainActor
    private func ask(_ request: Asking, loader: LoadPlayback, held: PlayerKept, tracks: TrackPicks, kind: ServerKind) async {
        if let title = held.kept.value.item {
            let answer = await loader.streams(title.id, request.picks)
            guard !Task.isCancelled else { return }
            let problem = problemOf(answer)
            let playing = held.kept.value.streams.playing
            // The file playing already shows the picks: only the other ways to play are renewed.
            let inPlace = request.switched && playing?.method == .directPlay ? playing : nil
            if problem == nil {
                held.kept.value.streams = if let inPlace {
                    renewed(answer, inPlace, request.picks)
                } else {
                    streamsOf(answer, title, request.picks, kind: kind, keep: playing)
                }
            } else if let inPlace {
                // The others play the old picks, so they go.
                held.kept.value.streams = Streams(offered: [inPlace], picks: request.picks)
            } else if let problem {
                // Carries on as it was.
                tracks.start(held.kept.value.streams.picks)
                tracks.remember(title, library: loader.library)
                held.notice.value = "Couldn't switch \(settingName(request.setting)): \(problem)"
                held.controls.value = Controls(shown: .all, presses: held.controls.value.presses + 1)
            }
        }
        held.asking.value = nil
    }

    /// A separate subtitle file the player can't load (an image one) isn't part of a directly played file. Plex's own stream carries the
    /// picked one, so it goes first there. Picture subtitles the player can't draw need the server's stream too.
    func needsServerStream(_ title: MediaItem, _ picks: Picks, kind: ServerKind) -> Bool {
        if kind == .plex && hasUnloadableSubtitles(title, picks) { return true }
        // Nothing here draws a picture subtitle: the server puts it in the video.
        return !launch.engines.drawsPictureSubtitles && subtitlesOf(title, picks)?.isPicture == true
    }
}

func milliseconds(_ length: Duration) -> Int64 {
    length.components.seconds * 1000 + length.components.attoseconds / 1_000_000_000_000_000
}
