import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// `canLeave`: there is a screen under this one.
@Composable
public func AccountsRoute(
    _ presenters: Instantiator<AccountsPresenter>,
    navigator: any Navigator,
    canLeave: Bool,
) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    AccountsScreen(screen: screen, onBack: canLeave ? { navigator.back() } : nil)
}
