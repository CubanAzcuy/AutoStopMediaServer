import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

/// What the code and connecting panels name while signing in to the Plex account (no server yet).
let accountName = "Plex"

let notSavedMessage = "Couldn't save the sign-in"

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

    // MARK: Where Back goes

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
}
