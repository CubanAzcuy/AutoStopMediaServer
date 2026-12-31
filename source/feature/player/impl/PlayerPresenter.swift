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

/// What the player is opened with: the key, and what makes its video engines (the screen's, which knows the platform).
public struct PlayerLaunch: Sendable {
    public var key: TitlePlayer
    public var engines: any VideoEngineFactory

    public init(key: TitlePlayer, engines: any VideoEngineFactory) {
        self.key = key
        self.engines = engines
    }
}

/// How long things wait; tests shorten them.
public struct PlayerTimings: Sendable {
    /// Black, with the controls up, this long after the end before leaving.
    public var afterEnd: Duration
    /// The controls hide this long after the last key, while playing.
    public var controlsFor: Duration
    public var noticeFor: Duration
    /// How often a playing video's position goes to the server.
    public var reportEvery: Duration
    /// How often to check whether a new stream is ready, before its first report.
    public var readyPoll: Duration

    public init(afterEnd: Duration = .seconds(3), controlsFor: Duration = .seconds(5), noticeFor: Duration = .seconds(5),
                reportEvery: Duration = .seconds(10), readyPoll: Duration = .milliseconds(500)) {
        self.afterEnd = afterEnd
        self.controlsFor = controlsFor
        self.noticeFor = noticeFor
        self.reportEvery = reportEvery
        self.readyPoll = readyPoll
    }
}

/// The ways to play `picks`, best first, and which one plays: the best, unless another was chosen. `picks` are what these streams (and the
/// tracks in them) play, which is behind what's picked while the server is being asked again.
private struct Streams: Hashable {
    var offered: [PlaybackStream] = []
    var selected = 0
    var picks = Picks(versionId: nil, audioId: nil, subtitleId: nil)

    var playing: PlaybackStream? { offered.indices.contains(selected) ? offered[selected] : nil }

    static func == (first: Streams, second: Streams) -> Bool {
        first.offered == second.offered && first.selected == second.selected && first.picks == second.picks
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(offered)
        hasher.combine(selected)
    }
}

/// New `picks` being asked about, after `setting` changed; `switched`: the file playing already shows them.
private struct Asking: Hashable {
    var picks: Picks
    var setting: PlaybackSetting
    var switched: Bool

    func hash(into hasher: inout Hasher) {
        hasher.combine(picks.versionId)
        hasher.combine(picks.audioId)
        hasher.combine(picks.subtitleId)
        hasher.combine(setting)
        hasher.combine(switched)
    }
}

/// The controls over the video; each key that wants them counts in `presses`, which restarts their hiding.
private struct Controls: Hashable {
    var shown = ControlsShown.hidden
    var presses = 0
}

private struct OpenedSession {
    var graph: SessionGraph?
}

/// What the server answered: the title, why it can't play, the ways to play it and the episodes around it.
private struct Kept {
    var item: MediaItem?
    var error: String?
    var streams = Streams()
    var neighbours = Neighbours()
    /// What quality is chosen from (see `chooseQuality`).
    var wish = QualityWish.auto
    /// From opening to the server's answer, for the stats.
    var answerMs: Int?
    /// The quality steps taken by themselves and the retries after errors, for the stats.
    var steps: [String] = []
}

/// The values kept while the player is on the back stack.
private struct PlayerKept {
    var kept: MutableState<Kept>
    /// Changed picks being asked about: a transcode bakes in the audio and subtitles, another version is another file.
    var asking: MutableState<Asking?>
    /// Played to the end: leaves in a moment, unless the playback panel is open.
    var ended: MutableState<Bool>
    var optionsOpen: MutableState<Bool>
    /// A mouse is moving: the controls stay up.
    var pointerHeld = mutableStateOf(false)
    var notice: MutableState<String?>
    /// Playback failed with no other way to play it: why.
    var failure: MutableState<String?>
    var controls: MutableState<Controls>
    /// Where a new video player starts: where the route says, then where the last one was.
    var startMs: MutableState<Int64>
    /// Paused now; a new video player starts that way, as the last one was left.
    var paused: MutableState<Bool>
}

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
    private let statsMemory: StatsMemory

    public init(launch: PlayerLaunch, signInManager: any SignInManager, libraryProviders: any LibraryProviders,
                endingReportEmails: any EndingReportEmails, phrases: any LoadingPhrases = DefaultLoadingPhrases(), timings: PlayerTimings = PlayerTimings(),
                statsMemory: StatsMemory = .visit) {
        self.launch = launch
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.endingReportEmails = endingReportEmails
        self.phrases = phrases
        self.timings = timings
        self.statsMemory = statsMemory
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
        let statsOpen = rememberRetained { mutableStateOf(statsMemory.open) }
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
        let conversions = rememberRetained { Conversions() }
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
            await load(opened, loader: loader, held: held, tracks: tracks, kind: active.kind, server: active.baseUrl)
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
                if let left = conversions.leaving(for: nil) {
                    let library = session.repository
                    // Goes even as the screen does.
                    Task { await library.endConversion(playSessionId: left) }
                }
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
        let sidecar = sidecarOf(shownItem, held.kept.value.streams, kind: active.kind)
        LaunchedEffect(AnyHashable([AnyHashable(controller.value.map { ObjectIdentifier($0) }), AnyHashable(shownStream),
                                    AnyHashable(shownItem), AnyHashable(sidecar)])) { _ in
            let kept = held.kept.value
            if let made = controller.value, let playing = kept.streams.playing, let title = kept.item {
                reporter.switching(to: playing, position: .milliseconds(made.positionMs))
                // The server stops making the stream that is left before it is asked for the next. In a task of its own: another
                // switch meanwhile must not cut the asking off.
                if let left = conversions.leaving(for: playing) {
                    let library = session.repository
                    await Task { await library.endConversion(playSessionId: left) }.value
                    guard !Task.isCancelled else { return }
                }
                conversions.opened(playing)
                made.play(playing, startMs: held.startMs.value, title: title.name, startPaused: held.paused.value,
                          subtitle: sidecarOf(title, kept.streams, kind: active.kind))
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
                                   AnyHashable(held.ended.value), AnyHashable(held.pointerHeld.value)])
        StartedEffect(hideKey) {
            if held.controls.value.shown != .hidden && !held.paused.value && !held.optionsOpen.value && !held.ended.value
                && !held.pointerHeld.value {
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
            case .streamTrouble(let trouble):
                guard kept.wish == .auto, let playing = kept.streams.playing, let now = rung(of: playing) else { break }
                var next = kept
                if choose(&next, playing: now, trouble: trouble) {
                    next.steps.append(stepLine(from: now, to: rung(of: next.streams.playing ?? playing), trouble))
                    held.kept.value = next
                }
            case .qualityPicked(let wish):
                launch.engines.saveQuality(wish.rawValue, server: active.baseUrl)
                var next = kept
                next.wish = wish
                // Auto is the server's order: its first.
                if wish == .auto { next.streams.selected = 0 }
                _ = choose(&next, playing: nil, trouble: nil)
                held.kept.value = next
            case .streamSelected(let index):
                if kept.streams.offered.indices.contains(index) {
                    if case .failed(let error)? = player?.engine.status {
                        held.kept.value.steps.append("After an error\(errorCode(error)): another stream")
                    }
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
                    held.kept.value.steps.append("Tried again after an error")
                    held.failure.value = nil
                    held.paused.value = false
                    player?.retry()
                }
            case .showControls(let shown): held.controls.value = Controls(shown: shown, presses: held.controls.value.presses + 1)
            case .hideControls: held.controls.value.shown = .hidden
            case .pointer(let state):
                held.pointerHeld.value = state == .moving
                if state == .moving {
                    held.controls.value = Controls(shown: .all, presses: held.controls.value.presses + 1)
                } else if state == .still && !held.paused.value && !held.optionsOpen.value && !held.ended.value {
                    held.controls.value.shown = .hidden
                }
            case .optionsShown(let open): held.optionsOpen.value = open
            case .statsShown(let open):
                statsMemory.open = open
                statsOpen.value = open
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
            shown.waitMessage = phrases.message(.playback, accent: active.kind == .plex ? .plex : .jellyfin)
            shown.ended = held.ended.value
            shown.notice = held.notice.value
            shown.controls = held.controls.value.shown
            if hasQualities(shownKept.streams.offered) {
                let format = fileFormat(versionOf(item, shownKept.streams.picks), audioId: shownKept.streams.picks.audioId)
                shown.quality = QualityShown(wish: shownKept.wish, how: how(playing, format: format))
            }
            if statsOpen.value {
                shown.stats = StatsFacts(stream: playing, version: versionOf(item, shownKept.streams.picks),
                                         audioId: shownKept.streams.picks.audioId, answerMs: shownKept.answerMs, steps: shownKept.steps)
            }
            nowPlaying = shown
        }
        let loading = shownKept.item == nil && error == nil
        return Screen(PlayerState(loadingMessage: loading ? phrases.message(.playback, accent: active.kind == .plex ? .plex : .jellyfin) : nil,
                                  error: error, nowPlaying: nowPlaying, canRetry: held.failure.value != nil),
                      eventSink)
    }

    @MainActor
    private func load(_ opened: TitlePlayer, loader: LoadPlayback, held: PlayerKept, tracks: TrackPicks, kind: ServerKind,
                      server: String) async {
        let began = ContinuousClock.now
        let loaded = await loader(opened)
        guard !Task.isCancelled else { return }
        let took = began.duration(to: .now)
        switch loaded {
        case .error(let error): held.kept.value.error = error.message
        case .content(let playback):
            tracks.start(playback.picks)
            var kept = held.kept.value
            kept.item = playback.item
            kept.answerMs = Int(milliseconds(took))
            kept.error = problemOf(playback.streams)
            kept.streams = streamsOf(playback.streams, playback.item, playback.picks, kind: kind)
            if hasQualities(kept.streams.offered) {
                kept.wish = launch.engines.savedQuality(server: server).flatMap { QualityWish(rawValue: $0) } ?? .auto
                _ = choose(&kept, playing: nil, trouble: nil)
            }
            held.kept.value = kept
            let neighbours = await loader.neighbours(playback.item)
            guard !Task.isCancelled else { return }
            held.kept.value.neighbours = neighbours
        }
    }

    private func stepLine(from: Rung, to: Rung?, _ trouble: StreamTrouble) -> String {
        "Auto: \(rungName(from)) to \(to.map { rungName($0) } ?? "?"), \(troubleName(trouble))"
    }

    private func rungName(_ rung: Rung) -> String {
        switch rung {
        case .original: "original"
        case .p1080: "1080p"
        case .p720: "720p"
        case .p480: "480p"
        }
    }

    private func troubleName(_ trouble: StreamTrouble) -> String {
        switch trouble {
        case .network: "network too slow"
        case .server: "server too slow"
        case .frames: "frames dropped"
        }
    }

    /// The player's own code, when the error is one: its words may name the server.
    private func errorCode(_ error: String) -> String {
        error.hasPrefix("ERROR_CODE_") && error.allSatisfy { $0.isUppercase || $0 == "_" } ? " (\(error))" : ""
    }

    /// Selects the stream `chooseQuality` picks; false: it stays.
    private func choose(_ kept: inout Kept, playing: Rung?, trouble: StreamTrouble?) -> Bool {
        let offered = Set(Rung.allCases.filter { index(of: $0, in: kept.streams.offered) != nil })
        let film = kept.item.flatMap { versionOf($0, kept.streams.picks)?.bitrateBps }.map { Int($0) }
        let situation = Situation(wish: kept.wish, playing: playing, offered: offered, filmBitrate: film, trouble: trouble)
        guard let choice = chooseQuality(situation), let at = index(of: choice, in: kept.streams.offered) else { return false }
        kept.streams.selected = at
        return true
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
                if let inPlace {
                    held.kept.value.streams = renewed(answer, inPlace, request.picks)
                } else {
                    var next = held.kept.value
                    next.streams = streamsOf(answer, title, request.picks, kind: kind, keep: playing)
                    if hasQualities(next.streams.offered) { _ = choose(&next, playing: nil, trouble: nil) }
                    held.kept.value = next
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

    /// The page that takes the player's place once `title` played to the end. Nil when going back is enough: to the grid (which swaps what
    /// was watched), or to the title's page that opened the player. A show's page for an episode in the full app.
    private func pageAfter(_ title: MediaItem, opened: TitlePlayer, active: AccountSession) -> TitleDetails? {
        if active.isGrid || opened.fromDetails { return nil }
        if !active.isSimpleApp, title.type == .episode, let seriesId = title.seriesId { return TitleDetails(itemId: seriesId) }
        return TitleDetails(itemId: title.id)
    }

    private func playerFor(_ episode: MediaItem, opened: TitlePlayer) -> TitlePlayer {
        let resume = episode.userData.resumePosition ?? .zero
        return TitlePlayer(itemId: episode.id, startMs: milliseconds(resume), fromDetails: opened.fromDetails)
    }

    /// Whether `episode` may be started now: the time isn't over, and what's left of it fits.
    private func mayPlay(_ episode: MediaItem, clock: any WatchClock, session: WatchSession? = nil) -> Bool {
        let length = episode.runtime.map { max($0 - (episode.userData.resumePosition ?? .zero), .zero) }
        if case .ended = session ?? clock.session { return false }
        return clock.fits(length ?? .seconds(Int64.max))
    }

    /// Whether `event` moves to an earlier position (or an earlier episode).
    private func goesBack(_ event: PlayerEvent, held: PlayerKept, positionMs: Int64) -> Bool {
        switch event {
        case .tapePressed(let direction): direction == .rewind
        case .skip(let forward): !forward
        case .seekTo(let target): target < positionMs
        case .previousChapter, .previousEpisode: true
        // Play pressed after the end starts again from the beginning.
        case .playPause: held.ended.value
        default: false
        }
    }

    private func rewindOffText(_ session: WatchSession) -> String {
        switch session {
        case .ended: "Rewind is off: time's up"
        case .active: "Rewind is off: less than \(TimeGrace.rewindBuffer.components.seconds / 60) minutes left"
        }
    }

    /// The notice is part of the controls: hidden ones show the title and time.
    private func shownForNotice(_ controls: Controls) -> Controls {
        Controls(shown: max(controls.shown, .timeline), presses: controls.presses + 1)
    }

    private func chapterStartsOf(_ item: MediaItem?) -> [Int64] {
        (item?.chapters ?? []).map { milliseconds($0.start) }.sorted()
    }

    /// What's playing and where it is, to report (the reporter says which event it is); nil before there's anything.
    private func reportOf(_ kept: Kept, _ player: PlaybackController) -> PlaybackReport? {
        guard let title = kept.item, let playing = kept.streams.playing else { return nil }
        let picks = kept.streams.picks
        return PlaybackReport(itemId: title.id, event: .progress, position: .milliseconds(player.positionMs), duration: title.runtime,
                              paused: !player.engine.playWhenReady, stream: playing, versionId: picks.versionId ?? title.versions.first?.id,
                              audioId: picks.audioId, subtitleId: picks.subtitleId)
    }

    /// The server's answer: the first plays, unless one is the same kind as `keep` (what was playing before a pick).
    private func streamsOf(_ answer: ApiResult<[PlaybackStream]>, _ title: MediaItem, _ picks: Picks, kind: ServerKind,
                           keep: PlaybackStream? = nil) -> Streams {
        let fromServer = needsServerStream(title, picks, kind: kind)
        var offered = streams(in: answer)
        let page = !launch.engines.sendsLoginWithFiles
        if page {
            // A page sends no login with a file: it is played where the server needs none (Jellyfin) and puts the file first,
            // which says this browser plays it. With nothing else it stays, and the player says it can't.
            let playable = offered.enumerated().filter {
                $0.element.method != .directPlay || $0.element.headers.isEmpty || (kind == .jellyfin && $0.offset == 0)
            }.map(\.element)
            if !playable.isEmpty { offered = playable }
        }
        if fromServer { offered = offered.filter { $0.method != .directPlay } + offered.filter { $0.method == .directPlay } }
        let wanted = fromServer && keep?.method == .directPlay ? nil : keep
        // On a page always the server's order: what it puts first depends on the picks.
        let same = page ? nil : offered.firstIndex { $0.method == wanted?.method && $0.format == wanted?.format }
        return Streams(offered: offered, selected: same ?? 0, picks: picks)
    }

    /// The server's new answer, keeping `playing` (the file as it is, with its play session) in the file's place.
    private func renewed(_ answer: ApiResult<[PlaybackStream]>, _ playing: PlaybackStream, _ picks: Picks) -> Streams {
        let fresh = streams(in: answer).map { $0.method == .directPlay ? playing : $0 }
        let offered = fresh.contains(playing) ? fresh : [playing] + fresh
        return Streams(offered: offered, selected: offered.firstIndex(of: playing) ?? 0, picks: picks)
    }

    private func streams(in answer: ApiResult<[PlaybackStream]>) -> [PlaybackStream] {
        if case .content(let streams) = answer { streams } else { [] }
    }

    /// Whether the playing file can simply play `picks` after `setting` changed: the same version, directly played.
    private func switchesInPlace(_ title: MediaItem, _ setting: PlaybackSetting, _ picks: Picks, _ streams: Streams, kind: ServerKind) -> Bool {
        setting != .version && (setting != .audio || launch.engines.switchesFileSound)
            && streams.playing?.method == .directPlay && streams.picks.versionId == picks.versionId
            && !needsServerStream(title, picks, kind: kind)
    }

    /// A separate subtitle file the player can't load (an image one) isn't part of a directly played file. Plex's own stream carries the
    /// picked one, so it goes first there. Picture subtitles the player can't draw need the server's stream too.
    private func needsServerStream(_ title: MediaItem, _ picks: Picks, kind: ServerKind) -> Bool {
        if kind == .plex && hasUnloadableSubtitles(title, picks) { return true }
        // Nothing here draws a picture subtitle: the server puts it in the video.
        return !launch.engines.drawsPictureSubtitles && subtitlesOf(title, picks)?.isPicture == true
    }

    private func hasUnloadableSubtitles(_ title: MediaItem, _ picks: Picks) -> Bool {
        guard let subtitles = subtitlesOf(title, picks) else { return false }
        return subtitles.isExternal && subtitles.toSidecar() == nil
    }

    private func subtitlesOf(_ title: MediaItem, _ picks: Picks) -> SubtitleTrack? {
        versionOf(title, picks)?.subtitles.first { $0.id == picks.subtitleId }
    }

    /// The picked subtitle file to load with a directly played stream (a server stream brings its own). Where no file is played
    /// (a web page), a Jellyfin stream gets the file beside it: for that device it sends text subtitles as files.
    private func sidecarOf(_ title: MediaItem?, _ streams: Streams, kind: ServerKind) -> SidecarSubtitle? {
        guard let title, let playing = streams.playing else { return nil }
        let beside = !launch.engines.sendsLoginWithFiles && kind == .jellyfin && subtitlesOf(title, streams.picks)?.isPicture != true
        guard playing.method == .directPlay || beside else { return nil }
        return subtitlesOf(title, streams.picks)?.toSidecar()
    }

    private func versionOf(_ title: MediaItem, _ picks: Picks) -> MediaVersion? {
        title.versions.first { $0.id == picks.versionId } ?? title.versions.first
    }

    /// Why playback stopped, in plain words. The player's own error is never shown: it may name the server.
    private func failureText(_ error: String) -> String {
        let code = String(error.prefix { $0 != ":" })
        if code == "ERROR_CODE_IO_BAD_HTTP_STATUS" || code == "ERROR_CODE_IO_FILE_NOT_FOUND" { return "The server couldn't send this" }
        if code == "ERROR_CODE_TIMEOUT" || code.hasPrefix("ERROR_CODE_IO_") { return launch.engines.unansweredText }
        let playing = ["ERROR_CODE_PARSING_", "ERROR_CODE_DECODER_", "ERROR_CODE_DECODING_", "ERROR_CODE_AUDIO_", "ERROR_CODE_DRM_"]
        if playing.contains(where: { code.hasPrefix($0) }) { return "This file can't be played on this device" }
        return "Playback stopped unexpectedly"
    }

    private func settingName(_ setting: PlaybackSetting) -> String {
        switch setting {
        case .version: "version"
        case .audio: "audio"
        case .subtitles: "subtitles"
        }
    }

    /// Why nothing can play, or nil.
    private func problemOf(_ answer: ApiResult<[PlaybackStream]>) -> String? {
        switch answer {
        case .error(let error): error.message
        case .content(let streams): streams.isEmpty ? "The server has no way to play this here" : nil
        }
    }

    /// The title, the picks as the details page's chips word them, the settings, and where the tracks are.
    private func nowPlayingOf(_ item: MediaItem, _ streams: Streams, _ playing: PlaybackStream, _ picks: Picks, _ player: PlaybackController,
                              _ startMs: Int64, kind: ServerKind) -> NowPlaying {
        let choices = playbackChoicesOf(versions: item.versions, versionId: picks.versionId, audioId: picks.audioId, subtitleId: picks.subtitleId)
        // Said, not left to be wondered about: a separate subtitle file that can't go over a directly played one.
        let notShown = playing.method == .directPlay && hasUnloadableSubtitles(item, picks)
        var subtitles = choices[.subtitles]?.selected?.short
        if subtitles != nil && picks.subtitleId == nil { subtitles = "Subtitles off" }
        if let short = subtitles, picks.subtitleId != nil, notShown { subtitles = "\(short) (separate file, can't be shown)" }
        let chips = [choices[.version]?.selected?.short, choices[.audio]?.selected?.short, subtitles].compactMap { $0 }
        // The tracks to play in the file are the ones these streams were asked for.
        let inFile = streams.picks
        let version = versionOf(item, inFile)
        // The picked tracks' places among the file's own (subtitles in separate files aren't in the file). The player's list may leave some
        // out, so it is matched by what each track is (see `matchTracks`).
        let audioPosition = version?.audio.firstIndex { $0.id == inFile.audioId }
        let embedded = (version?.subtitles ?? []).filter { !$0.isExternal }
        return NowPlaying(
            title: item.name,
            picks: chips.joined(separator: " · "),
            duration: item.runtime.map { clock($0) },
            stream: playing,
            startMs: startMs,
            durationMs: item.runtime.map { milliseconds($0) },
            chapterStartsMs: chapterStartsOf(item),
            streamOptions: streams.offered.map { StreamOption(label: label(of: $0), detail: detail(of: $0), selected: $0 == playing) },
            settings: choices,
            audioPosition: audioPosition,
            subtitlePosition: embedded.firstIndex { $0.id == inFile.subtitleId },
            fileAudio: (version?.audio ?? []).map { FileTrack($0) },
            fileSubtitles: embedded.map { FileTrack($0) },
            subtitlesOff: inFile.subtitleId == nil,
            sidecarSubtitle: sidecarOf(item, streams, kind: kind),
            player: PlayerHandle(player))
    }

    /// "Direct play", "Remux (server)", "Transcode (server)".
    private func label(of stream: PlaybackStream) -> String {
        if stream.converted { return stream.quality.map { "Converted (\($0))" } ?? "Converted (server)" }
        return switch stream.method {
        case .directPlay: "Direct play"
        case .directStream: "Remux (server)"
        case .transcode: "Transcode (server)"
        }
    }

    /// "MKV, as it is" / "HLS · TS segments".
    private func detail(of stream: PlaybackStream) -> String {
        let container = stream.container?.uppercased()
        return switch stream.format {
        case .file: [container, "as it is"].compactMap { $0 }.joined(separator: ", ")
        case .hls: ["HLS", container.map { "\($0) segments" }].compactMap { $0 }.joined(separator: " · ")
        }
    }
}

private func milliseconds(_ length: Duration) -> Int64 {
    length.components.seconds * 1000 + length.components.attoseconds / 1_000_000_000_000_000
}
