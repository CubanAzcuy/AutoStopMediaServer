import CorePresenter
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The keys while something plays. `onSkip`: an arrow skipped.
@Composable
func PlayingKeys(
    _ nowPlaying: NowPlaying,
    send: EventSink<PlayerEvent>,
    onSkip: @escaping () -> Void,
) {
    // One box for the keys, so that they take no lines of their own.
    Box {
        Shortcut(.character(" "), "pause") { send(.playPause) }
        Shortcut(.right, "forward") {
            send(.skip(forward: true))
            onSkip()
        }
        Shortcut(.left, "back", enabled: nowPlaying.rewindAllowed) {
            send(.skip(forward: false))
            onSkip()
        }
        Shortcut(.character("n"), "next episode", enabled: nowPlaying.hasNextEpisode) {
            send(.nextEpisode)
        }
        Shortcut(.character("p"), "previous episode", enabled: nowPlaying.hasPreviousEpisode) {
            send(.previousEpisode)
        }
        Shortcut(.character("a"), "audio", enabled: nowPlaying.settings.audio?.changeable == true) {
            if let next = nowPlaying.settings.audio.flatMap(nextOption) {
                send(.optionPicked(.audio, next.id))
            }
        }
        Shortcut(
            .character("s"),
            "subtitles",
            enabled: nowPlaying.settings.subtitles?.changeable == true,
        ) {
            if let next = nowPlaying.settings.subtitles.flatMap(nextOption) {
                send(.optionPicked(.subtitles, next.id))
            }
        }
    }
}
