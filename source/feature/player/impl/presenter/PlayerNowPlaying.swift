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

// What the screen shows of the title playing.
extension PlayerPresenter {
    func stateOf(_ scene: PlayerScene) -> PlayerState {
        let held = scene.held
        let shownKept = held.kept.value
        let accent: LoadingAccent = scene.active.kind == .plex ? .plex : .jellyfin
        let error = held.failure.value ?? shownKept.error
        let loading = shownKept.item == nil && error == nil
        return PlayerState(
            loadingMessage: loading ? phrases.message(.playback, accent: accent) : nil,
            error: error,
            nowPlaying: readyNowPlaying(scene, accent: accent),
            canRetry: held.failure.value != nil,
        )
    }

    /// Ready once there's something to play: the item, and at least one stream.
    private func readyNowPlaying(_ scene: PlayerScene, accent: LoadingAccent) -> NowPlaying? {
        let held = scene.held
        let shownKept = held.kept.value
        let clock = scene.session.watchClock
        guard let item = shownKept.item, let playing = shownKept.streams.playing,
            let player = scene.controller.value,
            held.failure.value == nil
        else { return nil }
        var shown = nowPlayingOf(item, playing, player, scene)
        shown.hasNextEpisode =
            shownKept.neighbours.next.map {
                mayPlay($0, clock: clock, session: scene.watchSession)
            } == true
        shown.hasPreviousEpisode =
            scene.rewindAllowed
            && shownKept.neighbours.previous.map {
                mayPlay($0, clock: clock, session: scene.watchSession)
            } == true
        shown.rewindAllowed = scene.rewindAllowed
        shown.scan = scene.scan
        shown.waitMessage = phrases.message(.playback, accent: accent)
        shown.ended = held.ended.value
        shown.notice = held.notice.value
        shown.controls = held.controls.value.shown
        addQualityAndStats(to: &shown, item, playing, held: held)
        return shown
    }

    /// The picks, as the details page's chips word them.
    private func chipsOf(
        _ choices: PlaybackChoices,
        _ item: MediaItem,
        _ playing: PlaybackStream,
        _ picks: Picks,
    ) -> [String] {
        // Said, not left to be wondered about: a separate subtitle file that can't go over a
        // directly played one.
        let notShown = playing.method == .directPlay && hasUnloadableSubtitles(item, picks)
        var subtitles = choices[.subtitles]?.selected?.short
        if subtitles != nil && picks.subtitleId == nil { subtitles = "Subtitles off" }
        if let short = subtitles, picks.subtitleId != nil, notShown {
            subtitles = "\(short) (separate file, can't be shown)"
        }
        return [choices[.version]?.selected?.short, choices[.audio]?.selected?.short, subtitles]
            .compactMap { $0 }
    }

    /// The title, the picks as the details page's chips word them, the settings, and where the
    /// tracks are.
    func nowPlayingOf(
        _ item: MediaItem,
        _ playing: PlaybackStream,
        _ player: PlaybackController,
        _ scene: PlayerScene,
    ) -> NowPlaying {
        let streams = scene.held.kept.value.streams
        let picks = scene.tracks.picks
        let startMs = scene.held.startMs.value
        let kind = scene.active.kind
        let choices = playbackChoicesOf(
            versions: item.versions,
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
        )
        let chips = chipsOf(choices, item, playing, picks)
        // The tracks to play in the file are the ones these streams were asked for.
        let inFile = streams.picks
        let version = versionOf(item, inFile)
        // The picked tracks' places among the file's own (subtitles in separate files aren't in the
        // file). The player's list may leave some out, so it is matched by what each track is (see
        // `matchTracks`).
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
            streamOptions: streams.offered.map {
                StreamOption(label: label(of: $0), detail: detail(of: $0), selected: $0 == playing)
            },
            settings: choices,
            audioPosition: audioPosition,
            subtitlePosition: embedded.firstIndex { $0.id == inFile.subtitleId },
            fileAudio: (version?.audio ?? []).map { FileTrack($0) },
            fileSubtitles: embedded.map { FileTrack($0) },
            subtitlesOff: inFile.subtitleId == nil,
            sidecarSubtitle: sidecarOf(item, streams, kind: kind),
            player: PlayerHandle(player),
        )
    }

    /// "Direct play", "Remux (server)", "Transcode (server)".
    func label(of stream: PlaybackStream) -> String {
        if stream.converted {
            return stream.quality.map { "Converted (\($0))" } ?? "Converted (server)"
        }
        return switch stream.method {
            case .directPlay: "Direct play"
            case .directStream: "Remux (server)"
            case .transcode: "Transcode (server)"
        }
    }

    /// "MKV, as it is" / "HLS · TS segments".
    func detail(of stream: PlaybackStream) -> String {
        let container = stream.container?.uppercased()
        return switch stream.format {
            case .file: [container, "as it is"].compactMap { $0 }.joined(separator: ", ")
            case .hls:
                ["HLS", container.map { "\($0) segments" }].compactMap { $0 }
                    .joined(separator: " · ")
        }
    }
}
