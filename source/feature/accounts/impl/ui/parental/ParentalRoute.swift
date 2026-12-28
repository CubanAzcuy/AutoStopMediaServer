import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// Parental controls (`ParentalControls`). Needs the signed-in owner.
@Composable
public func ParentalRoute(_ presenters: Instantiator<ParentalPresenter>, navigator: any Navigator) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    ParentalScreen(screen: screen)
}
