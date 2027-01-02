import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

/// What the code and connecting panels name while signing in to the Plex account (no server yet).
private let accountName = "Plex"

private let expiredCodeMessage = "The code expired"

private let notSavedMessage = "Couldn't save the sign-in"

/// Does each `Step`'s work and says which comes next.
struct SignInSteps: Sendable {
    let mediaApis: any MediaApis
    let serverStore: any ServerStore
    let completeSignIn: CompleteSignIn
    let serverAddressRules: any ServerAddressRules
    let phrases: any LoadingPhrases
    let pollInterval: Duration

    // MARK: From the screen

    /// The type was picked: Jellyfin finds the server first, Plex signs in to the account first.
    func first(_ kind: ServerKind) -> Step {
        switch mediaApis.server(kind: kind).signInFlow {
            case .addressFirst: .discovering(kind)
            case .accountFirst: .startingAccountSignIn(kind)
        }
    }

    /// Another user on a `saved` server: Jellyfin connects to it; Plex signs in to the account,
    /// then connects to it.
    func addUser(to saved: SavedServer) -> Step {
        switch mediaApis.server(kind: saved.kind).signInFlow {
            case .addressFirst:
                .connecting(
                    saved.kind,
                    address: normalizeServerAddress(saved.baseUrl),
                    account: nil,
                )
            case .accountFirst: .startingAccountSignIn(saved.kind)
        }
    }

    /// A server in the list: one of the Plex account's, or one found on the network.
    func picked(_ step: Step, server: DiscoveredServer) -> Step {
        guard case .pickServer(let kind, _, let account) = step else {
            guard case .discovering(let kind) = step else { return step }
            return .connecting(kind, address: normalizeServerAddress(server.address), account: nil)
        }
        if let account, let accountServer = account.servers.first(where: { $0.id == server.id }) {
            return .connectingAccountServer(kind, account: account, server: accountServer)
        }
        return .connecting(kind, address: normalizeServerAddress(server.address), account: account)
    }

    /// A tick in the list of the Plex account's servers, on or off.
    func toggled(_ step: Step, server: DiscoveredServer) -> Step {
        guard case .pickAccountServers(let kind, let account, let ticked, _) = step else {
            return step
        }
        return .pickAccountServers(
            kind,
            account: account,
            ticked: ticked.symmetricDifference([server.id]),
            error: nil,
        )
    }

    /// "Connect": the ticked servers, if any are.
    func connectTicked(_ step: Step) -> Step {
        guard case .pickAccountServers(let kind, let account, let ticked, _) = step, !ticked.isEmpty
        else { return step }
        return .connectingPicked(
            kind,
            account: account,
            ticked: ticked,
            connected: [],
            unreached: [],
        )
    }

    /// "Enter an address" instead of picking one.
    func enterAddress(_ step: Step) -> Step {
        switch step {
            case .pickServer(let kind, _, let account):
                .enterAddress(kind, address: "", error: nil, account: account)
            case .pickAccountServers(let kind, let account, _, _):
                .enterAddress(kind, address: "", error: nil, account: account)
            case .discovering(let kind): .enterAddress(kind, address: "", error: nil, account: nil)
            default: step
        }
    }

    /// The other way to sign in to the same server.
    func switched(_ step: Step, to method: SignInMethod) -> Step {
        switch (step, method) {
            case (.pollingCode(let kind, let server?, _, _), .password),
                (.startingCode(let kind, let server), .password),
                (.codeFailed(let kind, let server, _), .password):
                .password(kind, server: server, name: "", password: "", error: nil)
            case (.password(let kind, let server, _, _, _), .quickConnect),
                (.signingIn(let kind, let server, _, _), .quickConnect):
                .startingCode(kind, server: server)
            default: step
        }
    }

    /// A new code after one that can't be used.
    func newCode(_ step: Step) -> Step {
        switch step {
            case .pollingCode(let kind, let server, _, .some):
                server.map { .startingCode(kind, server: $0) } ?? .startingAccountSignIn(kind)
            case .codeFailed(let kind, let server, _): .startingCode(kind, server: server)
            default: step
        }
    }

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
                guard let saved = (try? await serverStore.server(baseUrl: baseUrl)) ?? nil else {
                    return .chooseType
                }
                return addUser(to: saved)
            case .discovering(let kind): return await discover(kind, onFound: onFound)
            case .connecting(let kind, let address, let account):
                return await connect(kind, address: address, account: account, device: device)
            case .startingAccountSignIn(let kind):
                switch await mediaApis.server(kind: kind).startSignIn(server: nil) {
                    case .content(let challenge):
                        return .pollingCode(kind, server: nil, challenge: challenge, error: nil)
                    case .error(let error):
                        return .enterAddress(kind, address: "", error: error.message, account: nil)
                }
            case .startingCode(let kind, let server):
                switch await mediaApis.server(kind: kind).startSignIn(server: server) {
                    case .content(let challenge):
                        return .pollingCode(kind, server: server, challenge: challenge, error: nil)
                    case .error(let error):
                        return .codeFailed(kind, server: server, error: error.message)
                }
            case .pollingCode(let kind, let server, let challenge, let error):
                return error == nil ? await poll(kind, server: server, challenge: challenge) : nil
            case .signingIn(let kind, let server, let name, let password):
                return await signIn(kind, server: server, name: name, password: password)
            case .listingAccountServers(let kind, let session):
                return await listAccountServers(kind, session: session, addingTo: addingTo)
            case .connectingAccountServer(let kind, let account, let server):
                switch await mediaApis.server(kind: kind)
                    .connect(account: account.session, server: server)
                {
                    case .content(let connected):
                        return .finishing(
                            kind,
                            server: connected.server,
                            session: connected.session,
                            shown: panel(step),
                        )
                    case .error(let error):
                        return .enterAddress(
                            kind,
                            address: "",
                            error: "\(server.name): \(error.message)",
                            account: account,
                        )
                }
            case .finishing(let kind, let server, let session, let shown):
                do {
                    try await completeSignIn.newSignIn(
                        kind: kind,
                        server: server,
                        session: session,
                    )
                } catch {
                    return .enterAddress(
                        kind,
                        address: server.baseUrl,
                        error: notSavedMessage,
                        account: nil,
                    )
                }
                return .signedIn(kind, shown: shown)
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
            case .chooseType, .pickServer, .pickAccountServers, .enterAddress, .password,
                .codeFailed, .signedIn:
                return nil
        }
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
            switch await api.startSignIn(server: server) {
                case .content(let challenge):
                    return .pollingCode(kind, server: server, challenge: challenge, error: nil)
                case .error(let error):
                    return .enterAddress(
                        kind,
                        address: address,
                        error: error.message,
                        account: nil,
                    )
            }
        }
        return device == .tv
            ? .startingCode(kind, server: server)
            : .password(kind, server: server, name: "", password: "", error: nil)
    }

    /// Connects the next ticked server. One that fails doesn't stop the rest; if none connected,
    /// back to the list, ticks kept.
    private func connectNext(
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
    private func save(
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

    /// The account's servers: the one a user is being added to, or the only one, goes straight
    /// through; several show the list, all ticked.
    private func listAccountServers(_ kind: ServerKind, session: Session, addingTo: String?) async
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

    // MARK: What a step looks like, and where Back goes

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
            case .finishing(_, _, _, let shown), .signedIn(_, let shown): return shown
        }
    }

    /// The step Back goes to; nil: leave the screen. Once a sign-in is being saved, it stays.
    func back(_ step: Step) -> Step? {
        switch step {
            case .chooseType, .openingSaved: nil
            case .discovering, .pickServer, .pickAccountServers, .enterAddress,
                .startingAccountSignIn, .listingAccountServers:
                .chooseType
            case .connectingPicked(let kind, let account, let ticked, _, _):
                .pickAccountServers(kind, account: account, ticked: ticked, error: nil)
            case .connecting(let kind, let address, let account):
                .enterAddress(kind, address: address, error: nil, account: account)
            case .connectingAccountServer(let kind, let account, _):
                account.servers.count > 1
                    ? .pickServer(kind, servers: account.servers.map(discovered), account: account)
                    : .chooseType
            case .startingCode(let kind, let server), .codeFailed(let kind, let server, _),
                .password(let kind, let server, _, _, _),
                .signingIn(let kind, let server, _, _):
                .enterAddress(kind, address: server.baseUrl, error: nil, account: nil)
            // The Plex account's code: back to the type picker. A server's: back to its address.
            case .pollingCode(let kind, let server, _, _):
                server.map { .enterAddress(kind, address: $0.baseUrl, error: nil, account: nil) }
                    ?? .chooseType
            case .finishing, .savingPicked, .signedIn: step
        }
    }

    /// The ticked servers, in list order.
    private func tickedServers(_ account: PlexAccount, _ ticked: Set<String>) -> [AccountServer] {
        account.servers.filter { ticked.contains($0.id) }
    }

    /// "Connecting to NAME (2 of 3)".
    private func progress(_ kind: ServerKind, servers: [AccountServer], index: Int)
        -> ServerAddPanel
    {
        .connecting(kind, name: "\(servers[index].name) (\(index + 1) of \(servers.count))")
    }

    /// "A", "A and B", "A, B and C".
    private func listed(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }

    private func offersPassword(_ kind: ServerKind) -> Bool {
        mediaApis.server(kind: kind) is any PasswordSignIn
    }

    /// An account server, shaped for the server list (the address is just the best one).
    private func discovered(_ server: AccountServer) -> DiscoveredServer {
        DiscoveredServer(id: server.id, name: server.name, address: server.addresses.first ?? "")
    }
}
