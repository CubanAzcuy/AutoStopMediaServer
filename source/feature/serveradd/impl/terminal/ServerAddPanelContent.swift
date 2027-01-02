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
    modifier: Modifier = .empty,
    openLink: @escaping (String) -> Bool,
) {
    Column(modifier, spacing: 1) {
        switch panel {
            case .chooseType: ChooseKind(send: send)
            case .searching(let kind, let message):
                WaitingLine("Looking for \(nameOf(kind)) servers on this network…")
                Text(message.destination, style: .dim)
                Shortcut(.control("e"), "enter an address") { send(.enterAddressClicked) }
            case .serversFound(let kind, let servers):
                FoundServers(kind, servers: servers, send: send)
            case .accountServers(_, let servers, let ticked, let error):
                AccountServers(servers, ticked: ticked, error: error, send: send)
            case .enterAddress(let kind, let address, let error):
                EnterAddress(kind, address: address, error: error, send: send)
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
}

@Composable
private func ChooseKind(send: EventSink<ServerAddEvent>) {
    Column(spacing: 1) {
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
    }
}

@Composable
private func FoundServers(
    _ kind: ServerKind,
    servers: [DiscoveredServer],
    send: EventSink<ServerAddEvent>,
) {
    Column(spacing: 1) {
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
    }
}

@Composable
private func AccountServers(
    _ servers: [DiscoveredServer],
    ticked: Set<String>,
    error: String?,
    send: EventSink<ServerAddEvent>,
) {
    Column(spacing: 1) {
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
    }
}

@Composable
private func EnterAddress(
    _ kind: ServerKind,
    address: String,
    error: String?,
    send: EventSink<ServerAddEvent>,
) {
    Column(spacing: 1) {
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
    }
}
