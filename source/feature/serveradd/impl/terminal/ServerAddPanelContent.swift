import CorePresenter
import CoreTerminalUI
import SdkApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// One step of adding a server, as the presenter has it.
@Composable
func ServerAddPanelContent(
    _ panel: ServerAddPanel,
    send: EventSink<ServerAddEvent>,
    openLink: @escaping (String) -> Bool,
) {
    switch panel {
        case .chooseType:
            Text("Which kind of server?")
            ChoiceList(
                ServerKind.allCases.map {
                    Choice(
                        id: $0.rawValue,
                        label: nameOf($0),
                        detail: $0 == .plex ? "with a code at plex.tv/link" : "by its address",
                    )
                },
                onMoved: { index in send(.typeHovered(ServerKind.allCases[index])) },
                onPicked: { index in send(.typePicked(ServerKind.allCases[index])) },
            )
        case .searching(let kind, let message):
            WaitingLine("Looking for \(nameOf(kind)) servers on this network…")
            Text(message.destination, style: .dim)
            Shortcut(.control("e"), "enter an address") { send(.enterAddressClicked) }
        case .serversFound(let kind, let servers):
            Text("\(nameOf(kind)) servers found:")
            ChoiceList(
                servers.map { Choice(id: $0.id, label: $0.name, detail: $0.address) } + [
                    Choice(id: "", label: "Enter an address")
                ],
                onPicked: { index in
                    if index < servers.count {
                        send(.serverPicked(servers[index]))
                    } else {
                        send(.enterAddressClicked)
                    }
                },
            )
        case .accountServers(_, let servers, let ticked, let error):
            Text("Your account's servers. Tick the ones to add:")
            ChoiceList(
                servers.map {
                    Choice(
                        id: $0.id,
                        label: (ticked.contains($0.id) ? "[x] " : "[ ] ") + $0.name,
                        detail: $0.address,
                    )
                },
                onToggled: { index in send(.serverToggled(servers[index])) },
                onPicked: { _ in send(.connectSelectedClicked) },
            )
            if let error { Text(error, color: .red) }
        case .enterAddress(let kind, let address, let error):
            Text("The address of the \(nameOf(kind)) server:")
            Panel("Address", modifier: Modifier.fillMaxWidth()) {
                TextField(
                    address,
                    onValueChange: { send(.addressChanged($0)) },
                    modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                    placeholder: "http://media.example:8096",
                    onSubmit: { send(.connectClicked) },
                )
            }
            if let error { Text(error, color: .red) }
        case .connecting(_, let name):
            WaitingLine("Connecting to \(name)…")
        case .connectedPartly(_, let name, let notice):
            Text("Signed in to \(name).", color: .green)
            Text(notice, color: .yellow)
        case .signInCode(let code):
            SignInCodePanel(code, send: send, openLink: openLink)
        case .signInPassword(let password):
            SignInPasswordPanel(password, send: send)
    }
}
