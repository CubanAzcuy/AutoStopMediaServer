import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// The grid look's search.
@Composable
public func GridSearchRoute(
    _ presenters: Instantiator<GridSearchPresenter>,
    navigator: any Navigator,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    GridSearchScreen(screen: screen)
}
