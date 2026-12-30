import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureServerAddApi
import FeatureServerAddImpl
import SdkApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The name of a kind of server, as its makers write it.
func nameOf(_ kind: ServerKind) -> String {
    switch kind {
    case .jellyfin: "Jellyfin"
    case .plex: "Plex"
    }
}

/// A sign-in code with room between its characters, to read across a room: `K 7 Q 2 M 9`.
func spacedOut(_ code: String) -> String { code.map(String.init).joined(separator: " ") }

/// Adding a server: Jellyfin by its address and then a Quick Connect code or a name and password, Plex by the code at plex.tv/link. The
/// presenter's panels, one at a time, in one box.
@Composable
func ServerAddScreen(_ parts: HourGlassParts, key: ServerAdd, navigator: any Navigator, canLeave: Bool) {
    let screen = rememberPresenter { parts.serverAdd(key) }.present(navigator: navigator)
    let state = screen.state
    let send = screen.eventSink
    // A desk: sign-in starts with what the presenter thinks right for a keyboard.
    LaunchedEffect(0) { _ in send(.shownOn(.desk)) }

    let atFirstStep = state.panel == .chooseType
    Column(Modifier.fillMaxSize()) {
        Panel("Add a server", modifier: Modifier.weight(1).fillMaxWidth()) {
            Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
                ServerAddPanelContent(state.panel, send: send, links: parts)
            }
        }
        StatusLine(parts.notices, keys: keysOf(state.panel, canLeave: canLeave))
    }
    if !canLeave { QuitsOnSecondEscape(parts.notices) }
    BackHandler(enabled: canLeave || !atFirstStep) { send(.backPressed) }
}

private func keysOf(_ panel: ServerAddPanel, canLeave: Bool) -> String {
    let back = canLeave || panel != .chooseType ? "esc back" : "esc esc quit"
    switch panel {
    case .chooseType, .serversFound: return "↑↓ choose · enter pick · \(back)"
    case .accountServers: return "↑↓ choose · space tick · enter connect · \(back)"
    case .searching: return "^E enter an address · \(back)"
    case .enterAddress: return "enter connect · \(back)"
    case .signInCode(let code):
        return (code.url == nil ? "" : "^O open the page · ") + (code.error == nil ? "" : "^N new code · ")
            + (code.offersPassword ? "^P name and password · " : "") + back
    case .signInPassword: return "tab next field · enter sign in · ^K a code instead · \(back)"
    case .connecting, .connectedPartly: return back
    }
}

@Composable
private func ServerAddPanelContent(_ panel: ServerAddPanel, send: EventSink<ServerAddEvent>, links parts: HourGlassParts) {
    switch panel {
    case .chooseType:
        Text("Which kind of server?")
        ChoiceList(ServerKind.allCases.map { Choice(id: $0.rawValue, label: nameOf($0), detail: $0 == .plex ? "with a code at plex.tv/link" : "by its address") },
                   onMoved: { index in send(.typeHovered(ServerKind.allCases[index])) },
                   onPicked: { index in send(.typePicked(ServerKind.allCases[index])) })
    case .searching(let kind, let message):
        Row(spacing: 1) {
            Spinner()
            Text("Looking for \(nameOf(kind)) servers on this network…")
        }
        Text(message.destination, style: .dim)
        Shortcut(.control("e"), "enter an address") { send(.enterAddressClicked) }
    case .serversFound(let kind, let servers):
        Text("\(nameOf(kind)) servers found:")
        ChoiceList(servers.map { Choice(id: $0.id, label: $0.name, detail: $0.address) } + [Choice(id: "", label: "Enter an address")],
                   onPicked: { index in
                       if index < servers.count { send(.serverPicked(servers[index])) } else { send(.enterAddressClicked) }
                   })
    case .accountServers(_, let servers, let ticked, let error):
        Text("Your account's servers. Tick the ones to add:")
        ChoiceList(servers.map { Choice(id: $0.id, label: (ticked.contains($0.id) ? "[x] " : "[ ] ") + $0.name, detail: $0.address) },
                   onToggled: { index in send(.serverToggled(servers[index])) },
                   onPicked: { _ in send(.connectSelectedClicked) })
        if let error { Text(error, color: .red) }
    case .enterAddress(let kind, let address, let error):
        Text("The address of the \(nameOf(kind)) server:")
        Panel("Address", modifier: Modifier.fillMaxWidth()) {
            TextField(address, onValueChange: { send(.addressChanged($0)) }, modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                      placeholder: "http://media.example:8096", onSubmit: { send(.connectClicked) })
        }
        if let error { Text(error, color: .red) }
    case .connecting(_, let name):
        Row(spacing: 1) {
            Spinner()
            Text("Connecting to \(name)…")
        }
    case .connectedPartly(_, let name, let notice):
        Text("Signed in to \(name).", color: .green)
        Text(notice, color: .yellow)
    case .signInCode(let code):
        SignInCode(code, send: send, parts: parts)
    case .signInPassword(let password):
        SignInPassword(password, send: send)
    }
}

/// The code to approve somewhere else, large and alone.
@Composable
private func SignInCode(_ code: SignInCodePanelState, send: EventSink<ServerAddEvent>, parts: HourGlassParts) {
    Text("Sign in to \(code.serverName)", style: .bold)
    if let url = code.url {
        Text("Open \(url) on a phone or computer, sign in, and enter this code:")
    } else if code.kind == .jellyfin {
        Text("In \(nameOf(code.kind)) on a phone or computer, open Quick Connect and enter this code:")
    } else {
        Text("Enter this code where \(nameOf(code.kind)) asks for it:")
    }
    if let shown = code.code {
        Box(Modifier.border(.double, color: .cyan).padding(horizontal: 3, vertical: 1)) {
            Text(spacedOut(shown), color: .cyan, style: .bold)
        }
        if code.error == nil {
            Row(spacing: 1) {
                Spinner()
                Text("Waiting for it to be approved…", style: .dim)
            }
        }
    } else {
        Row(spacing: 1) {
            Spinner()
            Text("Asking for a code…", style: .dim)
        }
    }
    if let error = code.error { Text(error, color: .red) }
    // The presenter gives a new code only after one that can no longer be used.
    Shortcut(.control("n"), "new code", enabled: code.error != nil) { send(.newCodeClicked) }
    Shortcut(.control("p"), "name and password", enabled: code.offersPassword) { send(.methodPicked(.password)) }
    Shortcut(.control("o"), "open the page", enabled: code.url != nil) {
        if let url = code.url, !parts.links.open(url) { parts.notices.show("Couldn't open a browser. The address is \(url)") }
    }
}

/// A name and a password. The password is never drawn.
@Composable
private func SignInPassword(_ state: SignInPasswordPanelState, send: EventSink<ServerAddEvent>) {
    Text("Sign in to \(state.serverName)", style: .bold)
    Panel("Name", modifier: Modifier.fillMaxWidth()) {
        TextField(state.name, onValueChange: { send(.nameChanged($0)) }, modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                  onSubmit: { send(.signInClicked) })
    }
    Panel("Password", modifier: Modifier.fillMaxWidth()) {
        TextField(state.password, onValueChange: { send(.passwordChanged($0)) }, modifier: Modifier.fillMaxWidth(), mask: "•",
                  onSubmit: { send(.signInClicked) })
    }
    if state.busy {
        Row(spacing: 1) {
            Spinner()
            Text("Signing in…", style: .dim)
        }
    }
    if let error = state.error { Text(error, color: .red) }
    Shortcut(.control("k"), "a code instead") { send(.methodPicked(.quickConnect)) }
}
