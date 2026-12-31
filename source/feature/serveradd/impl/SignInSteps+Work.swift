import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

private let expiredCodeMessage = "The code expired"

private let notSavedMessage = "Couldn't save the sign-in"

extension SignInSteps {
    // MARK: The work

    /// Does `step`'s work and returns the step after it; nil when it waits for the user. `addingTo`: the saved server a user is being added to.
    /// `onFound`: a server answered, while discovering.
    @MainActor
    func next(_ step: Step, addingTo: String?, device: ServerAddDevice, onFound: (DiscoveredServer) -> Void) async -> Step? {
        switch step {
        case .openingSaved(let baseUrl):
            guard let saved = (try? await serverStore.server(baseUrl: baseUrl)) ?? nil else { return .chooseType }
            return addUser(to: saved)
        case .discovering(let kind): return await discover(kind, onFound: onFound)
        case .connecting(let kind, let address, let account): return await connect(kind, address: address, account: account, device: device)
        case .startingAccountSignIn(let kind):
            switch await mediaApis.server(kind: kind).startSignIn(server: nil) {
            case .content(let challenge): return .pollingCode(kind, server: nil, challenge: challenge, error: nil)
            case .error(let error): return .enterAddress(kind, address: "", error: error.message, account: nil)
            }
        case .startingCode(let kind, let server):
            switch await mediaApis.server(kind: kind).startSignIn(server: server) {
            case .content(let challenge): return .pollingCode(kind, server: server, challenge: challenge, error: nil)
            case .error(let error): return .codeFailed(kind, server: server, error: error.message)
            }
        case .pollingCode(let kind, let server, let challenge, let error):
            return error == nil ? await poll(kind, server: server, challenge: challenge) : nil
        case .signingIn(let kind, let server, let name, let password): return await signIn(kind, server: server, name: name, password: password)
        case .listingAccountServers(let kind, let session): return await listAccountServers(kind, session: session, addingTo: addingTo)
        case .connectingAccountServer(let kind, let account, let server):
            switch await mediaApis.server(kind: kind).connect(account: account.session, server: server) {
            case .content(let connected): return .finishing(kind, server: connected.server, session: connected.session, shown: panel(step))
            case .error(let error): return .enterAddress(kind, address: "", error: "\(server.name): \(error.message)", account: account)
            }
        case .finishing(let kind, let server, let session, let shown):
            do {
                try await completeSignIn.newSignIn(kind: kind, server: server, session: session)
            } catch {
                return .enterAddress(kind, address: server.baseUrl, error: notSavedMessage, account: nil)
            }
            return .signedIn(kind, shown: shown)
        case .connectingPicked(let kind, let account, let ticked, let connected, let unreached):
            return await connectNext(kind, account: account, ticked: ticked, connected: connected, unreached: unreached)
        case .savingPicked(let kind, let account, let ticked, let connected, let unreached):
            return await save(kind, account: account, ticked: ticked, connected: connected, unreached: unreached, shown: panel(step))
        case .chooseType, .pickServer, .pickAccountServers, .enterAddress, .password, .codeFailed, .signedIn: return nil
        }
    }

    /// Searches the network until the search window is over. No answers (or a failed search): the address field.
    @MainActor
    private func discover(_ kind: ServerKind, onFound: (DiscoveredServer) -> Void) async -> Step {
        var found: [DiscoveredServer] = []
        for await result in mediaApis.server(kind: kind).discover() {
            guard case .content(let server) = result else { return .enterAddress(kind, address: "", error: nil, account: nil) }
            found.removeAll { $0.id == server.id }
            found.append(server)
            onFound(server)
        }
        return found.isEmpty ? .enterAddress(kind, address: "", error: nil, account: nil) : .pickServer(kind, servers: found, account: nil)
    }

    /// Checks the address and starts sign-in on it; a failure goes back to the address with the reason.
    private func connect(_ kind: ServerKind, address: String, account: PlexAccount?, device: ServerAddDevice) async -> Step {
        let api = mediaApis.server(kind: kind)
        let server: ServerInfo
        switch await api.connect(address: address) {
        case .content(let connected): server = connected
        case .error(let error): return .enterAddress(kind, address: address, error: error.message, account: account)
        }
        // Plex, already signed in to the account: that sign-in works on the server too, so no second code.
        if let account {
            var session = account.session
            session.baseUrl = server.baseUrl
            return .finishing(kind, server: server, session: session, shown: .connecting(kind, name: address))
        }
        guard api is any PasswordSignIn else {
            switch await api.startSignIn(server: server) {
            case .content(let challenge): return .pollingCode(kind, server: server, challenge: challenge, error: nil)
            case .error(let error): return .enterAddress(kind, address: address, error: error.message, account: nil)
            }
        }
        return device == .tv ? .startingCode(kind, server: server) : .password(kind, server: server, name: "", password: "", error: nil)
    }

    /// Connects the next ticked server. One that fails doesn't stop the rest; if none connected, back to the list, ticks kept.
    private func connectNext(_ kind: ServerKind, account: PlexAccount, ticked: Set<String>, connected: [ServerSignIn],
                             unreached: [String]) async -> Step {
        let servers = tickedServers(account, ticked)
        let server = servers[connected.count + unreached.count]
        var connected = connected
        var unreached = unreached
        switch await mediaApis.server(kind: kind).connect(account: account.session, server: server) {
        case .content(let signIn): connected.append(signIn)
        case .error: unreached.append(server.name)
        }
        if connected.count + unreached.count < servers.count {
            return .connectingPicked(kind, account: account, ticked: ticked, connected: connected, unreached: unreached)
        }
        if connected.isEmpty {
            return .pickAccountServers(kind, account: account, ticked: ticked, error: "Couldn't reach \(listed(unreached))")
        }
        return .savingPicked(kind, account: account, ticked: ticked, connected: connected, unreached: unreached)
    }

    /// Saves every connected server. Each sign-in becomes the active one as it is saved, so they go in from last to first: the first in the
    /// list ends up signed in (and the saved servers, last used first, keep the list's order). `shown`: what stays on screen if all went well.
    private func save(_ kind: ServerKind, account: PlexAccount, ticked: Set<String>, connected: [ServerSignIn], unreached: [String],
                      shown: ServerAddPanel) async -> Step {
        var saved: [String] = []
        var unsaved: [String] = []
        for signIn in connected.reversed() {
            do {
                try await completeSignIn.newSignIn(kind: kind, server: signIn.server, session: signIn.session)
                saved.insert(signIn.server.name, at: 0)
            } catch {
                unsaved.insert(signIn.server.name, at: 0)
            }
        }
        guard let active = saved.first else {
            return .pickAccountServers(kind, account: account, ticked: ticked, error: notSavedMessage)
        }
        var failures: [String] = []
        if !unreached.isEmpty { failures.append("Couldn't reach \(listed(unreached))") }
        if !unsaved.isEmpty { failures.append("Couldn't save \(listed(unsaved))") }
        if failures.isEmpty { return .signedIn(kind, shown: shown) }
        return .signedIn(kind, shown: .connectedPartly(kind, name: active, notice: failures.joined(separator: ". ")))
    }

    /// Asks every `pollInterval` whether the code was approved.
    private func poll(_ kind: ServerKind, server: ServerInfo?, challenge: SignInChallenge) async -> Step? {
        let api = mediaApis.server(kind: kind)
        while true {
            do { try await Task.sleep(for: pollInterval) } catch { return nil }
            switch await api.checkSignIn(challenge: challenge) {
            case .content(let session):
                guard let session else { continue }   // not approved yet
                guard let server else { return .listingAccountServers(kind, session: session) }
                return .finishing(kind, server: server, session: session,
                                  shown: panel(.pollingCode(kind, server: server, challenge: challenge, error: nil)))
            case .error(let error):
                if case .notFound = error { return .pollingCode(kind, server: server, challenge: challenge, error: expiredCodeMessage) }
                return .pollingCode(kind, server: server, challenge: challenge, error: error.message)
            }
        }
    }

    private func signIn(_ kind: ServerKind, server: ServerInfo, name: String, password: String) async -> Step? {
        guard let passwords = mediaApis.server(kind: kind) as? any PasswordSignIn else { return nil }
        switch await passwords.signIn(server: server, name: name, password: password) {
        case .content(let session):
            let shown = ServerAddPanel.signInPassword(SignInPasswordPanelState(serverName: server.name, name: name, password: password, busy: true))
            return .finishing(kind, server: server, session: session, shown: shown)
        case .error(let error):
            var message = error.message
            if case .signInRejected = error { message = "Wrong name or password" }
            return .password(kind, server: server, name: name, password: password, error: message)
        }
    }

    /// The account's servers: the one a user is being added to, or the only one, goes straight through; several show the list, all ticked.
    private func listAccountServers(_ kind: ServerKind, session: Session, addingTo: String?) async -> Step {
        let servers: [AccountServer]
        switch await mediaApis.server(kind: kind).accountServers(account: session) {
        case .content(let listed): servers = listed
        case .error(let error):
            return .enterAddress(kind, address: "", error: error.message, account: PlexAccount(session: session, servers: []))
        }
        let account = PlexAccount(session: session, servers: servers)
        if let addingTo {
            let wanted = normalizeServerAddress(addingTo)
            if let server = servers.first(where: { $0.addresses.contains { normalizeServerAddress($0) == wanted } }) {
                return .connectingAccountServer(kind, account: account, server: server)
            }
        }
        if servers.isEmpty { return .enterAddress(kind, address: "", error: "No servers on this Plex account", account: account) }
        if servers.count == 1 { return .connectingAccountServer(kind, account: account, server: servers[0]) }
        if addingTo != nil { return .pickServer(kind, servers: servers.map(discovered), account: account) }
        return .pickAccountServers(kind, account: account, ticked: Set(servers.map(\.id)), error: nil)
    }

    /// "A", "A and B", "A, B and C".
    private func listed(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }
}
