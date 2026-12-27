import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

@Composable
public func AccountsRoute(_ presenters: Instantiator<AccountsPresenter>, navigator: any Navigator) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    AccountsScreen(screen: screen)
}
