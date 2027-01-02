import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// What shows while the saved sign-in is looked for.
@Composable
func StartScreen(modifier: Modifier = .empty) {
    Column(modifier.fillMaxSize().padding(1)) {
        Text("Hour Glass", style: .bold)
        WaitingLine("Looking for a saved sign-in…", style: .dim)
    }
}
