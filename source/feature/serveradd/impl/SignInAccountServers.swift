import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

/// The Plex account's servers: listing them, connecting to the ticked ones and saving them.
extension SignInSteps {
    func connect(
        _ kind: ServerKind,
        account: PlexAccount,
        server: AccountServer,
        shown: ServerAddPanel,
    ) async -> Step {
        switch await mediaApis.server(kind: kind)
            .connect(account: account.session, server: server)
        {
            case .content(let connected):
                .finishing(
                    kind,
                    server: connected.server,
                    session: connected.session,
                    shown: shown,
                )
            case .error(let error):
                .enterAddress(
                    kind,
                    address: "",
                    error: "\(server.name): \(error.message)",
                    account: account,
                )
        }
    }

    /// Connects the next ticked server. One that fails doesn't stop the rest; if none connected,
    /// back to the list, ticks kept.
    func connectNext(
        _ kind: ServerKind,
        account: PlexAccount,
        ticked: Set<String>,
        connected: [ServerSignIn],
        unreached: [String],
    ) async -> Step {
        let servers = tickedServers(account, ticked)
        let server = servers[connected.count + unreached.count]
        var connected = connected
        var unreached = unreached
        switch await mediaApis.server(kind: kind).connect(account: account.session, server: server)
        {
            case .content(let signIn): connected.append(signIn)
            case .error: unreached.append(server.name)
        }
        if connected.count + unreached.count < servers.count {
            return .connectingPicked(
                kind,
                account: account,
                ticked: ticked,
                connected: connected,
                unreached: unreached,
            )
        }
        if connected.isEmpty {
            return .pickAccountServers(
                kind,
                account: account,
                ticked: ticked,
                error: "Couldn't reach \(listed(unreached))",
            )
        }
        return .savingPicked(
            kind,
            account: account,
            ticked: ticked,
            connected: connected,
            unreached: unreached,
        )
    }

    /// Saves every connected server. Each sign-in becomes the active one as it is saved, so they go
    /// in from last to first: the first in the list ends up signed in (and the saved servers, last
    /// used first, keep the list's order). `shown`: what stays on screen if all went well.
    func save(
        _ kind: ServerKind,
        account: PlexAccount,
        ticked: Set<String>,
        connected: [ServerSignIn],
        unreached: [String],
        shown: ServerAddPanel,
    ) async -> Step {
        var saved: [String] = []
        var unsaved: [String] = []
        for signIn in connected.reversed() {
            do {
                try await completeSignIn.newSignIn(
                    kind: kind,
                    server: signIn.server,
                    session: signIn.session,
                )
                saved.insert(signIn.server.name, at: 0)
            } catch {
                unsaved.insert(signIn.server.name, at: 0)
            }
        }
        guard let active = saved.first else {
            return .pickAccountServers(
                kind,
                account: account,
                ticked: ticked,
                error: notSavedMessage,
            )
        }
        var failures: [String] = []
        if !unreached.isEmpty { failures.append("Couldn't reach \(listed(unreached))") }
        if !unsaved.isEmpty { failures.append("Couldn't save \(listed(unsaved))") }
        if failures.isEmpty { return .signedIn(kind, shown: shown) }
        return .signedIn(
            kind,
            shown: .connectedPartly(kind, name: active, notice: failures.joined(separator: ". ")),
        )
    }

    /// The account's servers: the one a user is being added to, or the only one, goes straight
    /// through; several show the list, all ticked.
    func listAccountServers(_ kind: ServerKind, session: Session, addingTo: String?) async
        -> Step
    {
        let servers: [AccountServer]
        switch await mediaApis.server(kind: kind).accountServers(account: session) {
            case .content(let listed): servers = listed
            case .error(let error):
                return .enterAddress(
                    kind,
                    address: "",
                    error: error.message,
                    account: PlexAccount(session: session, servers: []),
                )
        }
        let account = PlexAccount(session: session, servers: servers)
        if let addingTo {
            let wanted = normalizeServerAddress(addingTo)
            if let server = servers.first(where: {
                $0.addresses.contains { normalizeServerAddress($0) == wanted }
            }) {
                return .connectingAccountServer(kind, account: account, server: server)
            }
        }
        if servers.isEmpty {
            return .enterAddress(
                kind,
                address: "",
                error: "No servers on this Plex account",
                account: account,
            )
        }
        if servers.count == 1 {
            return .connectingAccountServer(kind, account: account, server: servers[0])
        }
        if addingTo != nil {
            return .pickServer(kind, servers: servers.map(discovered), account: account)
        }
        return .pickAccountServers(
            kind,
            account: account,
            ticked: Set(servers.map(\.id)),
            error: nil,
        )
    }
}
