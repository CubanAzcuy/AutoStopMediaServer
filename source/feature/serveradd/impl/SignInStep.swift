import CoreStorageApi
import CoreUILogic
import SdkApi
import SdkSession

/// The Plex account that signed in: its `session`, and its `servers` once listed.
struct PlexAccount: Hashable, Sendable {
    var session: Session
    var servers: [AccountServer]
}

/// Where adding a server is. Each step holds only what it needs. It is compared whole: a new step
/// stops the last one's work.
enum Step: Hashable, Sendable {
    case chooseType
    /// Deep link: reading the saved server a user is being added to.
    case openingSaved(baseUrl: String)
    /// Looking for servers on the network.
    case discovering(ServerKind)
    /// Picking one of `servers`: found on the network, or the Plex `account`'s (only when a user is
    /// being added and the saved server isn't among them).
    case pickServer(ServerKind, servers: [DiscoveredServer], account: PlexAccount?)
    /// Ticking which of the Plex `account`'s servers to connect; `ticked` holds their ids. `error`:
    /// why the last try connected none.
    case pickAccountServers(ServerKind, account: PlexAccount, ticked: Set<String>, error: String?)
    /// Connecting the ticked servers one after another, in list order. `connected` and `unreached`
    /// (names) are how the ones before went.
    case connectingPicked(
        ServerKind,
        account: PlexAccount,
        ticked: Set<String>,
        connected: [ServerSignIn],
        unreached: [String],
    )
    /// Saving every server that connected, and starting the session on the first.
    case savingPicked(
        ServerKind,
        account: PlexAccount,
        ticked: Set<String>,
        connected: [ServerSignIn],
        unreached: [String],
    )
    /// Typing an address. `error`: why the last try failed.
    case enterAddress(ServerKind, address: String, error: String?, account: PlexAccount?)
    /// Connecting to `address` (the Plex `account`'s sign-in works there too).
    case connecting(ServerKind, address: String, account: PlexAccount?)
    /// Plex: asking for a code to sign in to the account with.
    case startingAccountSignIn(ServerKind)
    /// Plex: the account is signed in; asking for its servers.
    case listingAccountServers(ServerKind, session: Session)
    /// Plex: connecting to one of the account's servers (trying its addresses).
    case connectingAccountServer(ServerKind, account: PlexAccount, server: AccountServer)
    /// Asking `server` for a code.
    case startingCode(ServerKind, server: ServerInfo)
    /// Showing the code until it's approved. `server`: the one it signs in to; nil: the Plex
    /// account. `error`: it can't be used any more.
    case pollingCode(ServerKind, server: ServerInfo?, challenge: SignInChallenge, error: String?)
    /// Typing a name and password.
    case password(ServerKind, server: ServerInfo, name: String, password: String, error: String?)
    /// Checking the name and password.
    case signingIn(ServerKind, server: ServerInfo, name: String, password: String)
    /// The server refused to start a code, but the user can try again or use a password.
    case codeFailed(ServerKind, server: ServerInfo, error: String)
    /// Approved: saving the server and user, and starting the session. `shown`: what stays on
    /// screen.
    case finishing(ServerKind, server: ServerInfo, session: Session, shown: ServerAddPanel)
    case signedIn(ServerKind, shown: ServerAddPanel)
}

extension Step {
    /// The server type it is adding; nil before one is known.
    var kind: ServerKind? {
        switch self {
            case .chooseType, .openingSaved: nil
            case .discovering(let kind), .startingAccountSignIn(let kind): kind
            case .pickServer(let kind, _, _), .enterAddress(let kind, _, _, _),
                .connecting(let kind, _, _), .listingAccountServers(let kind, _),
                .connectingAccountServer(let kind, _, _), .pickAccountServers(let kind, _, _, _),
                .connectingPicked(let kind, _, _, _, _),
                .savingPicked(let kind, _, _, _, _), .startingCode(let kind, _),
                .pollingCode(let kind, _, _, _),
                .password(let kind, _, _, _, _), .signingIn(let kind, _, _, _),
                .codeFailed(let kind, _, _), .finishing(let kind, _, _, _),
                .signedIn(let kind, _):
                kind
        }
    }
}
