import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

@Composable
public func HomeRoute(_ presenters: Instantiator<HomePresenter>, navigator: any Navigator) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    HomeScreen(screen: screen)
}
