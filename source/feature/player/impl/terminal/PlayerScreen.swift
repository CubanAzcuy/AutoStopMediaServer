import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The player's screen: the title, where it is, and the keys; or, with the video drawn on the
/// terminal, only the keys. Every key goes through the presenter, so its rules hold.
@Composable
func PlayerScreen(
    _ state: PlayerState,
    playing: TerminalPlaying,
    eventSink send: EventSink<PlayerEvent>,
    modifier: Modifier = .empty,
    onStop: @escaping () -> Void,
) {
    Column(modifier.fillMaxSize()) {
        Panel(state.nowPlaying?.title ?? "Playing", modifier: Modifier.weight(1).fillMaxWidth()) {
            Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
                if let nowPlaying = state.nowPlaying {
                    NowPlayingPanel(nowPlaying, playing: playing, send: send, onStop: onStop)
                } else if let error = state.error {
                    Text("Couldn't play: \(error)", color: .red)
                    if state.canRetry { Shortcut(.character("r"), "retry") { send(.retry) } }
                } else {
                    WaitingLine(
                        state.loadingMessage.map { "Loading \($0.destination)…" } ?? "Loading…"
                    )
                }
            }
        }
        StatusLine(keys: playerKeyLine(state))
    }
    BackHandler { onStop() }
    Shortcut(.character("q"), "stop") { onStop() }
}
