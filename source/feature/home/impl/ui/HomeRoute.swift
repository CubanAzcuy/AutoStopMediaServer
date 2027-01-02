import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

@Composable
public func HomeRoute(
    _ presenters: Instantiator<HomePresenter>,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    HomeScreen(screen: screen, modifier: modifier)
}
