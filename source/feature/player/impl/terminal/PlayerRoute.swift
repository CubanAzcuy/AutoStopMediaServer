import CoreNavigation
import CorePresenter
import FeatureMainApi
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The player: the app's own presenter over a player that is another program (`playing`), which
/// shows the video in a window of its own or draws it on the terminal. Leaving the screen closes
/// the player.
@Composable
public func PlayerRoute(
    _ presenters: Instantiator<PlayerPresenter>,
    key: TitlePlayer,
    playing: TerminalPlaying,
    navigator: any Navigator,
    modifier: Modifier = .empty,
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
        modifier: modifier,
        onStop: { navigator.back() },
    )
}
