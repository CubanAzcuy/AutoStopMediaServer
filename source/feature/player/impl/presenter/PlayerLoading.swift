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

// Asking the server: for the title when the player opens, and for its streams when the picks
// change.
extension PlayerPresenter {
    @MainActor
    func load(
        _ opened: TitlePlayer,
        loader: LoadPlayback,
        held: PlayerKept,
        tracks: TrackPicks,
        kind: ServerKind,
        server: String,
    ) async {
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
                kept.streams = streamsOf(
                    playback.streams,
                    playback.item,
                    playback.picks,
                    kind: kind,
                )
                if hasQualities(kept.streams.offered) {
                    kept.wish =
                        launch.engines.savedQuality(server: server)
                        .flatMap { QualityWish(rawValue: $0) } ?? .auto
                    _ = choose(&kept, playing: nil, trouble: nil)
                }
                held.kept.value = kept
                let neighbours = await loader.neighbours(playback.item)
                guard !Task.isCancelled else { return }
                held.kept.value.neighbours = neighbours
        }
    }

    /// Asks the server for the streams of new picks.
    @MainActor
    func ask(
        _ request: Asking,
        loader: LoadPlayback,
        held: PlayerKept,
        tracks: TrackPicks,
        kind: ServerKind,
    ) async {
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
                    next.streams = streamsOf(
                        answer,
                        title,
                        request.picks,
                        kind: kind,
                        keep: playing,
                    )
                    if hasQualities(next.streams.offered) {
                        _ = choose(&next, playing: nil, trouble: nil)
                    }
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
                held.controls.value = Controls(
                    shown: .all,
                    presses: held.controls.value.presses + 1,
                )
            }
        }
        held.asking.value = nil
    }

    /// A separate subtitle file the player can't load (an image one) isn't part of a directly
    /// played file. Plex's own stream carries the picked one, so it goes first there. Picture
    /// subtitles the player can't draw need the server's stream too.
    func needsServerStream(_ title: MediaItem, _ picks: Picks, kind: ServerKind) -> Bool {
        if kind == .plex && hasUnloadableSubtitles(title, picks) { return true }
        // Nothing here draws this picture subtitle: the server puts it in the video.
        guard !launch.engines.drawsPictureSubtitles, let subtitles = subtitlesOf(title, picks),
            subtitles.isPicture
        else { return false }
        return !drawnFromItsFile(subtitles, kind: kind)
    }
}
