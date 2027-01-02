import CorePresenter
import CoreTerminalUI
import SdkApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The code to approve somewhere else, large and alone.
@Composable
func SignInCodePanel(
    _ code: SignInCodePanelState,
    send: EventSink<ServerAddEvent>,
    openLink: @escaping (String) -> Bool,
) {
    let notices = LocalNotices.current
    Text("Sign in to \(code.serverName)", style: .bold)
    if let url = code.url {
        Text("Open \(url) on a phone or computer, sign in, and enter this code:")
    } else if code.kind == .jellyfin {
        Text(
            """
            In \(nameOf(code.kind)) on a phone or computer, open Quick Connect and enter this \
            code:
            """
        )
    } else {
        Text("Enter this code where \(nameOf(code.kind)) asks for it:")
    }
    if let shown = code.code {
        Box(Modifier.border(.double, color: .cyan).padding(horizontal: 3, vertical: 1)) {
            Text(spacedOut(shown), color: .cyan, style: .bold)
        }
        if code.error == nil {
            WaitingLine("Waiting for it to be approved…", style: .dim)
        }
    } else {
        WaitingLine("Asking for a code…", style: .dim)
    }
    if let error = code.error { Text(error, color: .red) }
    // The presenter gives a new code only after one that can no longer be used.
    Shortcut(.control("n"), "new code", enabled: code.error != nil) { send(.newCodeClicked) }
    Shortcut(.control("p"), "name and password", enabled: code.offersPassword) {
        send(.methodPicked(.password))
    }
    Shortcut(.control("o"), "open the page", enabled: code.url != nil) {
        if let url = code.url, !openLink(url) {
            notices.show("Couldn't open a browser. The address is \(url)")
        }
    }
}
