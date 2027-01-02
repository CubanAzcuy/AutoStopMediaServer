import CoreNavigation
import CorePresenter
import SafeDI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The Movies or the Shows tab.
@Composable
public func LibraryRoute(
    _ presenters: Instantiator<LibraryPresenter>,
    type: LibraryType,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenters.instantiate(type) }.present(navigator: navigator)
    LibraryScreen(screen: screen, type: type, modifier: modifier)
}
