import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The Music tab.
@Composable
public func MusicRoute(
    _ presenters: Instantiator<MusicPresenter>,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    MusicScreen(screen: screen, modifier: modifier)
}
