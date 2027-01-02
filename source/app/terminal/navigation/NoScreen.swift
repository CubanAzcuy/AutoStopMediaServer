import CoreNavigation
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A key with no screen here. The navigator never opens one, so this shows only if the command is
/// started at one.
@Composable
func NoScreen(navigator: any Navigator, canLeave: Bool) {
    Column(Modifier.fillMaxSize()) {
        Text("This screen is not in the terminal yet.", modifier: Modifier.weight(1))
        StatusLine(keys: canLeave ? "esc back" : "esc esc quit")
    }
    if !canLeave { QuitsOnSecondEscape() }
    BackHandler(enabled: canLeave) { navigator.back() }
}
