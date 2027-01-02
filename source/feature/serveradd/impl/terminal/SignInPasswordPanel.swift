import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A name and a password. The password is never drawn.
@Composable
func SignInPasswordPanel(
    _ state: SignInPasswordPanelState,
    send: EventSink<ServerAddEvent>,
    modifier: Modifier = .empty,
) {
    Column(modifier, spacing: 1) {
        Text("Sign in to \(state.serverName)", style: .bold)
        Panel("Name", modifier: Modifier.fillMaxWidth()) {
            TextField(
                state.name,
                onValueChange: { send(.nameChanged($0)) },
                modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                onSubmit: { send(.signInClicked) },
            )
        }
        Panel("Password", modifier: Modifier.fillMaxWidth()) {
            TextField(
                state.password,
                onValueChange: { send(.passwordChanged($0)) },
                modifier: Modifier.fillMaxWidth(),
                mask: "•",
                onSubmit: { send(.signInClicked) },
            )
        }
        if state.busy {
            WaitingLine("Signing in…", style: .dim)
        }
        if let error = state.error { Text(error, color: .red) }
        Shortcut(.control("k"), "a code instead") { send(.methodPicked(.quickConnect)) }
    }
}
