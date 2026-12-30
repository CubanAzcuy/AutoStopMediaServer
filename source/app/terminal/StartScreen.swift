import CoreNavigation
import CorePresenter
import FeatureStartImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The start: the saved-session check, without the boot animation. The presenter goes on to adding a server, the accounts or the library.
@Composable
func StartScreen(_ parts: HourGlassParts, navigator: any Navigator) {
    let screen = rememberPresenter(parts.start).present(navigator: navigator)
    // The typed-out boot log is for a TV: skipped at once, so only the check is waited for.
    LaunchedEffect(0) { _ in screen.eventSink(.skip) }
    // Nothing to press here: the check is the work the command waits for.
    let terminal = LocalTerminal.current
    DisposableEffect(0) {
        terminal.beginWork()
        return { terminal.endWork() }
    }
    Column(Modifier.fillMaxSize().padding(1)) {
        Text("Hour Glass", style: .bold)
        Row(spacing: 1) {
            Spinner()
            Text("Looking for a saved sign-in…", style: .dim)
        }
    }
}
