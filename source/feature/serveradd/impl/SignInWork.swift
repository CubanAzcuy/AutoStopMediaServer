import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

private let expiredCodeMessage = "The code expired"

/// A step's work against the server: finding it, connecting and signing in.
extension SignInSteps {
    // MARK: The work

    /// Does `step`'s work and returns the step after it; nil when it waits for the user.
    /// `addingTo`: the saved server a user is being added to. `onFound`: a server answered, while
    /// discovering.
    @MainActor
    func next(
        _ step: Step,
        addingTo: String?,
        device: ServerAddDevice,
        onFound: (DiscoveredServer) -> Void,
    ) async -> Step? {
        switch step {
            case .openingSaved(let baseUrl):
                guard let saved = try? await serverStore.server(baseUrl: baseUrl) else {
                    return .chooseType
                }
                return addUser(to: saved)
            case .discovering(let kind): return await discover(kind, onFound: onFound)
            case .connecting(let kind, let address, let account):
                return await connect(kind, address: address, account: account, device: device)
            case .startingCode(let kind, let server):
                return await startCode(kind, server: server)
            case .pollingCode(let kind, let server, let challenge, let error):
                return error == nil ? await poll(kind, server: server, challenge: challenge) : nil
            case .signingIn(let kind, let server, let name, let password):
                return await signIn(kind, server: server, name: name, password: password)
            case .finishing(let kind, let server, let session, let shown):
                return await finish(kind, server: server, session: session, shown: shown)
            default: return await nextForAccount(step, addingTo: addingTo)
        }
    }

    /// The steps with the Plex account; nil for a step that waits for the user.
    @MainActor
    private func nextForAccount(_ step: Step, addingTo: String?) async -> Step? {
        switch step {
            case .startingAccountSignIn(let kind): return await startAccountSignIn(kind)
            case .listingAccountServers(let kind, let session):
                return await listAccountServers(kind, session: session, addingTo: addingTo)
            case .connectingAccountServer(let kind, let account, let server):
                return await connect(kind, account: account, server: server, shown: panel(step))
            case .connectingPicked(let kind, let account, let ticked, let connected, let unreached):
                return await connectNext(
                    kind,
                    account: account,
                    ticked: ticked,
                    connected: connected,
                    unreached: unreached,
                )
            case .savingPicked(let kind, let account, let ticked, let connected, let unreached):
                return await save(
                    kind,
                    account: account,
                    ticked: ticked,
                    connected: connected,
                    unreached: unreached,
                    shown: panel(step),
                )
            default: return nil
        }
    }

    private func startAccountSignIn(_ kind: ServerKind) async -> Step {
        switch await mediaApis.server(kind: kind).startSignIn(server: nil) {
            case .content(let challenge):
                .pollingCode(kind, server: nil, challenge: challenge, error: nil)
            case .error(let error):
                .enterAddress(kind, address: "", error: error.message, account: nil)
        }
    }

    private func startCode(_ kind: ServerKind, server: ServerInfo) async -> Step {
        switch await mediaApis.server(kind: kind).startSignIn(server: server) {
            case .content(let challenge):
                .pollingCode(kind, server: server, challenge: challenge, error: nil)
            case .error(let error): .codeFailed(kind, server: server, error: error.message)
        }
    }

    /// The sign-in is saved; then the panel says so.
    private func finish(
        _ kind: ServerKind,
        server: ServerInfo,
        session: Session,
        shown: ServerAddPanel,
    ) async -> Step {
        do {
            try await completeSignIn.newSignIn(kind: kind, server: server, session: session)
        } catch {
            return .enterAddress(
                kind,
                address: server.baseUrl,
                error: notSavedMessage,
                account: nil,
            )
        }
        return .signedIn(kind, shown: shown)
    }

    /// Searches the network until the search window is over. No answers (or a failed search): the
    /// address field.
    @MainActor
    private func discover(_ kind: ServerKind, onFound: (DiscoveredServer) -> Void) async -> Step {
        var found: [DiscoveredServer] = []
        for await result in mediaApis.server(kind: kind).discover() {
            guard case .content(let server) = result else {
                return .enterAddress(kind, address: "", error: nil, account: nil)
            }
            found.removeAll { $0.id == server.id }
            found.append(server)
            onFound(server)
        }
        return found.isEmpty
            ? .enterAddress(kind, address: "", error: nil, account: nil)
            : .pickServer(kind, servers: found, account: nil)
    }

    /// Checks the address and starts sign-in on it; a failure goes back to the address with the
    /// reason.
    private func connect(
        _ kind: ServerKind,
        address: String,
        account: PlexAccount?,
        device: ServerAddDevice,
    ) async -> Step {
        if let refusal = serverAddressRules.refusal(for: address) {
            return .enterAddress(kind, address: address, error: refusal, account: account)
        }
        let api = mediaApis.server(kind: kind)
        let server: ServerInfo
        switch await api.connect(address: address) {
            case .content(let connected): server = connected
            case .error(let error):
                return .enterAddress(
                    kind,
                    address: address,
                    error: serverAddressRules.explanation(of: error),
                    account: account,
                )
        }
        // Plex, already signed in to the account: that sign-in works on the server too, so no
        // second code.
        if let account {
            var session = account.session
            session.baseUrl = server.baseUrl
            return .finishing(
                kind,
                server: server,
                session: session,
                shown: .connecting(kind, name: address),
            )
        }
        guard api is any PasswordSignIn else {
            return await startCode(on: server, api: api, kind: kind, address: address)
        }
        return device == .tv
            ? .startingCode(kind, server: server)
            : .password(kind, server: server, name: "", password: "", error: nil)
    }

    /// A server without passwords: the code at once; a failure goes back to the address.
    private func startCode(
        on server: ServerInfo,
        api: any ServerApi,
        kind: ServerKind,
        address: String,
    ) async -> Step {
        switch await api.startSignIn(server: server) {
            case .content(let challenge):
                .pollingCode(kind, server: server, challenge: challenge, error: nil)
            case .error(let error):
                .enterAddress(kind, address: address, error: error.message, account: nil)
        }
    }

    /// Asks every `pollInterval` whether the code was approved.
    private func poll(_ kind: ServerKind, server: ServerInfo?, challenge: SignInChallenge) async
        -> Step?
    {
        let api = mediaApis.server(kind: kind)
        while true {
            do { try await Task.sleep(for: pollInterval) } catch { return nil }
            switch await api.checkSignIn(challenge: challenge) {
                case .content(let session):
                    guard let session else { continue }  // not approved yet
                    guard let server else { return .listingAccountServers(kind, session: session) }
                    return .finishing(
                        kind,
                        server: server,
                        session: session,
                        shown: panel(
                            .pollingCode(kind, server: server, challenge: challenge, error: nil)
                        ),
                    )
                case .error(let error):
                    if case .notFound = error {
                        return .pollingCode(
                            kind,
                            server: server,
                            challenge: challenge,
                            error: expiredCodeMessage,
                        )
                    }
                    return .pollingCode(
                        kind,
                        server: server,
                        challenge: challenge,
                        error: error.message,
                    )
            }
        }
    }

    private func signIn(_ kind: ServerKind, server: ServerInfo, name: String, password: String)
        async -> Step?
    {
        guard let passwords = mediaApis.server(kind: kind) as? any PasswordSignIn else {
            return nil
        }
        switch await passwords.signIn(server: server, name: name, password: password) {
            case .content(let session):
                let shown = ServerAddPanel.signInPassword(
                    SignInPasswordPanelState(
                        serverName: server.name,
                        name: name,
                        password: password,
                        busy: true,
                    )
                )
                return .finishing(kind, server: server, session: session, shown: shown)
            case .error(let error):
                var message = serverAddressRules.explanation(of: error)
                if case .signInRejected = error { message = "Wrong name or password" }
                return .password(
                    kind,
                    server: server,
                    name: name,
                    password: password,
                    error: message,
                )
        }
    }
}
