import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// The Music tab.
/// composelint:ignore ModifierMissing - a whole screen
@Composable
public func MusicRoute(_ presenters: Instantiator<MusicPresenter>, navigator: any Navigator) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    MusicScreen(screen: screen)
}
