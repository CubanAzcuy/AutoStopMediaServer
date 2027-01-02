import CoreNavigation
import CorePresenter
import FeatureMainApi
import SafeDI
import SwiftMultiplatformRuntime

/// `key` says what to play.
@Composable  // composelint:ignore ModifierMissing - a whole screen
public func PlayerRoute(
    _ presenters: Instantiator<PlayerPresenter>,
    key: TitlePlayer,
    navigator: any Navigator,
) {
    let engines = rememberPlatformEngines()
    let screen = rememberPresenter {
        presenters.instantiate(PlayerLaunch(key: key, engines: engines))
    }
    .present(navigator: navigator)
    PlayerScreen(screen: screen, onBack: { navigator.back() })
}
