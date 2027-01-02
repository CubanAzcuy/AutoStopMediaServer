import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

/// What each step shows.
extension SignInSteps {
    // One case for each step.
    // swiftlint:disable cyclomatic_complexity
    /// What the screen shows for `step`. `found`: the servers that have answered so far, while
    /// discovering.
    func panel(_ step: Step, found: [DiscoveredServer] = []) -> ServerAddPanel {
        switch step {
            case .chooseType: return .chooseType
            case .openingSaved(let baseUrl): return .connecting(nil, name: baseUrl)
            case .discovering(let kind):
                let message = phrases.message(
                    .addServer,
                    accent: kind == .plex ? .plex : .jellyfin,
                )
                return found.isEmpty
                    ? .searching(kind, message) : .serversFound(kind, servers: found)
            case .pickServer(let kind, let servers, _):
                return .serversFound(kind, servers: servers)
            case .pickAccountServers(let kind, let account, let ticked, let error):
                return .accountServers(
                    kind,
                    servers: account.servers.map(discovered),
                    ticked: ticked,
                    error: error,
                )
            case .connectingPicked(let kind, let account, let ticked, let connected, let unreached):
                return progress(
                    kind,
                    servers: tickedServers(account, ticked),
                    index: connected.count + unreached.count,
                )
            case .savingPicked(let kind, let account, let ticked, _, _):
                let servers = tickedServers(account, ticked)
                return progress(kind, servers: servers, index: servers.count - 1)
            case .enterAddress(let kind, let address, let error, _):
                return .enterAddress(kind, address: address, error: error)
            case .connecting(let kind, let address, _): return .connecting(kind, name: address)
            case .startingAccountSignIn(let kind), .listingAccountServers(let kind, _):
                return .connecting(kind, name: accountName)
            case .connectingAccountServer(let kind, _, let server):
                return .connecting(kind, name: server.name)
            case .finishing(_, _, _, let shown), .signedIn(_, let shown): return shown
            case .startingCode, .codeFailed, .pollingCode, .password, .signingIn:
                return signInPanel(step)
        }
    }
    // swiftlint:enable cyclomatic_complexity

    /// The code and password panels.
    private func signInPanel(_ step: Step) -> ServerAddPanel {
        switch step {
            case .startingCode(let kind, let server):
                return .signInCode(
                    SignInCodePanelState(
                        kind: kind,
                        serverName: server.name,
                        code: nil,
                        offersPassword: offersPassword(kind),
                    )
                )
            case .codeFailed(let kind, let server, let error):
                return .signInCode(
                    SignInCodePanelState(
                        kind: kind,
                        serverName: server.name,
                        code: nil,
                        error: error,
                        offersPassword: offersPassword(kind),
                    )
                )
            case .pollingCode(let kind, let server, let challenge, let error):
                return .signInCode(
                    SignInCodePanelState(
                        kind: kind,
                        serverName: server?.name ?? accountName,
                        code: challenge.code,
                        url: challenge.url,
                        error: error,
                        offersPassword: server != nil && offersPassword(kind),
                    )
                )
            default: return passwordPanel(step)
        }
    }

    private func passwordPanel(_ step: Step) -> ServerAddPanel {
        switch step {
            case .password(_, let server, let name, let password, let error):
                return .signInPassword(
                    SignInPasswordPanelState(
                        serverName: server.name,
                        name: name,
                        password: password,
                        error: error,
                    )
                )
            case .signingIn(_, let server, let name, let password):
                return .signInPassword(
                    SignInPasswordPanelState(
                        serverName: server.name,
                        name: name,
                        password: password,
                        busy: true,
                    )
                )
            default: return .chooseType  // not a sign-in step
        }
    }

    /// The ticked servers, in list order.
    func tickedServers(_ account: PlexAccount, _ ticked: Set<String>) -> [AccountServer] {
        account.servers.filter { ticked.contains($0.id) }
    }

    /// "Connecting to NAME (2 of 3)".
    func progress(_ kind: ServerKind, servers: [AccountServer], index: Int)
        -> ServerAddPanel
    {
        .connecting(kind, name: "\(servers[index].name) (\(index + 1) of \(servers.count))")
    }

    /// "A", "A and B", "A, B and C".
    func listed(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }

    func offersPassword(_ kind: ServerKind) -> Bool {
        mediaApis.server(kind: kind) is any PasswordSignIn
    }

    /// An account server, shaped for the server list (the address is just the best one).
    func discovered(_ server: AccountServer) -> DiscoveredServer {
        DiscoveredServer(id: server.id, name: server.name, address: server.addresses.first ?? "")
    }
}
