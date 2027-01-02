import CoreNavigation
import CorePresenter
import FeatureMainApi
import SafeDI
import SwiftMultiplatformRuntime

/// The player: the app's own presenter over a player that is another program (`playing`), which
/// shows the video in a window of its own or draws it on the terminal. Leaving the screen closes
/// the player.
@Composable  // composelint:ignore ModifierMissing - a whole screen
public func PlayerRoute(
    _ presenters: Instantiator<PlayerPresenter>,
    key: TitlePlayer,
    playing: TerminalPlaying,
    navigator: any Navigator,
) {
    let screen = rememberPresenter {
        presenters.instantiate(PlayerLaunch(key: key, engines: playing.engines))
    }
    .present(navigator: navigator)
    LaunchedEffect(0) { _ in playing.opened() }
    PlayerScreen(
        screen.state,
        playing: playing,
        eventSink: screen.eventSink,
        onStop: { navigator.back() },
    )
}
