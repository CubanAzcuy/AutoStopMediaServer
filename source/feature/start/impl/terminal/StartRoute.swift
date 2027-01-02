import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The start: the saved-session check, without the boot animation. The presenter goes on to adding
/// a server, the accounts or the library.
@Composable
public func StartRoute(
    _ presenter: Instantiator<StartPresenter>,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let screen = rememberPresenter { presenter.instantiate() }.present(navigator: navigator)
    // The typed-out boot log is for a TV: skipped at once, so only the check is waited for.
    LaunchedEffect(0) { _ in screen.eventSink(.skip) }
    // Nothing to press here: the check is the work the command waits for.
    let terminal = LocalTerminal.current
    DisposableEffect(0) {
        terminal.beginWork()
        return { terminal.endWork() }
    }
    StartScreen(modifier: modifier)
}
