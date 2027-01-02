import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The presenter's panels, one at a time, in one box, over the key line.
@Composable
func ServerAddScreen(
    _ state: ServerAddState,
    canLeave: Bool,
    openLink: @escaping (String) -> Bool,
    eventSink send: EventSink<ServerAddEvent>,
) {
    let atFirstStep = state.panel == .chooseType
    Column(Modifier.fillMaxSize()) {
        Panel("Add a server", modifier: Modifier.weight(1).fillMaxWidth()) {
            Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
                ServerAddPanelContent(state.panel, send: send, openLink: openLink)
            }
        }
        StatusLine(keys: serverAddKeyLine(state.panel, canLeave: canLeave))
    }
    if !canLeave { QuitsOnSecondEscape() }
    BackHandler(enabled: canLeave || !atFirstStep) { send(.backPressed) }
}
