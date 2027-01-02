import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// The start screen, driven by `StartPresenter`, which moves on by itself once it decides where to
/// go.
@Composable
public func StartRoute(_ presenters: Instantiator<StartPresenter>, navigator: any Navigator) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    StartScreen(screen: screen)
}
