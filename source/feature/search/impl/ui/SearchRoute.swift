import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The Search tab.
@Composable
public func SearchRoute(
    _ presenters: Instantiator<SearchPresenter>,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    SearchScreen(screen: screen, modifier: modifier)
}
