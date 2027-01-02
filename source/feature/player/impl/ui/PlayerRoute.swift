import CoreNavigation
import CorePresenter
import FeatureMainApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `key` says what to play.
@Composable
public func PlayerRoute(
    _ presenters: Instantiator<PlayerPresenter>,
    key: TitlePlayer,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let engines = rememberPlatformEngines()
    let screen = rememberPresenter {
        presenters.instantiate(PlayerLaunch(key: key, engines: engines))
    }
    .present(navigator: navigator)
    PlayerScreen(screen: screen, onBack: { navigator.back() }, modifier: modifier)
}
