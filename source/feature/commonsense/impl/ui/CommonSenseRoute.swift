import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The Common Sense page. Needs someone signed in.
@Composable
public func CommonSenseRoute(
    _ presenters: Instantiator<CommonSensePresenter>,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    CommonSenseScreen(screen: screen, modifier: modifier)
}
