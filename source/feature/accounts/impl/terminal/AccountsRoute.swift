import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The saved accounts: pick one to sign in, with its PIN when it has one. `canLeave`: there is a
/// screen to go back to.
@Composable
public func AccountsRoute(
    _ presenter: Instantiator<AccountsPresenter>,
    navigator: any Navigator,
    canLeave: Bool,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenter.instantiate() }.present(navigator: navigator)
    AccountsScreen(
        screen.state,
        canLeave: canLeave,
        eventSink: screen.eventSink,
        modifier: modifier,
    )
}
