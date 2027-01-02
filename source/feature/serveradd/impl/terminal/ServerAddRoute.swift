import CoreNavigation
import CorePresenter
import FeatureServerAddApi
import SafeDI
import SwiftMultiplatformRuntime

/// Adding a server: Jellyfin by its address and then a Quick Connect code or a name and password,
/// Plex by the code at plex.tv/link. `openLink`: opens an address in the computer's browser, false
/// when it couldn't. `canLeave`: there is a screen to go back to.
@Composable
public func ServerAddRoute(
    _ presenters: Instantiator<ServerAddPresenter>,
    key: ServerAdd,
    navigator: any Navigator,
    canLeave: Bool,
    openLink: @escaping (String) -> Bool,
) {
    let screen = rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator)
    // A desk: sign-in starts with what the presenter thinks right for a keyboard.
    LaunchedEffect(0) { _ in screen.eventSink(.shownOn(.desk)) }
    ServerAddScreen(
        screen.state,
        canLeave: canLeave,
        openLink: openLink,
        eventSink: screen.eventSink,
    )
}
