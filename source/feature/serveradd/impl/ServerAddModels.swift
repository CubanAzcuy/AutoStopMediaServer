import CorePresenter
import CoreUILogic
import SdkApi

/// The add-server screen. The background and title stay; only `panel` changes. `background`: the
/// server type focused or picked; the screen colours itself to match.
public struct ServerAddState: UiState {
    public var background: ServerKind
    public var panel: ServerAddPanel

    public init(background: ServerKind = .jellyfin, panel: ServerAddPanel = .chooseType) {
        self.background = background
        self.panel = panel
    }
}

/// What kind of thing the screen is drawn on, as far as the presenter cares: a TV starts Jellyfin's
/// sign-in with Quick Connect, since typing a password with a remote is slow.
public enum ServerAddDevice: Equatable, Sendable { case tv, phone, desk }

/// The two ways to sign in to a Jellyfin server.
public enum SignInMethod: Hashable, Sendable { case password, quickConnect }

/// What the screen's panel shows.
public enum ServerAddPanel: Hashable, Sendable {
    /// Jellyfin or Plex.
    case chooseType
    /// Looking for servers on the network.
    case searching(ServerKind, LoadingMessage)
    /// Servers that answered (pick one).
    case serversFound(ServerKind, servers: [DiscoveredServer])
    /// The Plex account's servers, each ticked or not; `ticked` holds ids. `error`: why the last
    /// try connected none.
    case accountServers(
        ServerKind,
        servers: [DiscoveredServer],
        ticked: Set<String>,
        error: String?,
    )
    /// Typing an address. `error` is why the last try failed, if it did.
    case enterAddress(ServerKind, address: String, error: String?)
    /// Checking the address and starting sign-in. `kind` is nil while a saved server is being read.
    case connecting(ServerKind?, name: String)
    /// Signed in to `name`, but not to every server that was ticked: `notice` says which.
    case connectedPartly(ServerKind, name: String, notice: String)
    /// The code to approve: Quick Connect for Jellyfin, plex.tv/link for Plex.
    case signInCode(SignInCodePanelState)
    /// Jellyfin by name and password.
    case signInPassword(SignInPasswordPanelState)
}

/// `code` is nil while it's being asked for. `url` is the page where it's entered (for a QR code).
/// With `error` the code can't be used any more. `offersPassword`: a name and password can be used
/// instead.
public struct SignInCodePanelState: Hashable, Sendable {
    public var kind: ServerKind
    public var serverName: String
    public var code: String?
    public var url: String?
    public var error: String?
    public var offersPassword: Bool

    public init(
        kind: ServerKind,
        serverName: String,
        code: String?,
        url: String? = nil,
        error: String? = nil,
        offersPassword: Bool = false,
    ) {
        self.kind = kind
        self.serverName = serverName
        self.code = code
        self.url = url
        self.error = error
        self.offersPassword = offersPassword
    }
}

/// `busy`: the name and password are being checked.
public struct SignInPasswordPanelState: Hashable, Sendable {
    public var serverName: String
    public var name: String
    public var password: String
    public var error: String?
    public var busy: Bool

    public init(
        serverName: String,
        name: String = "",
        password: String = "",
        error: String? = nil,
        busy: Bool = false,
    ) {
        self.serverName = serverName
        self.name = name
        self.password = password
        self.error = error
        self.busy = busy
    }
}

public enum ServerAddEvent: UiEvent {
    /// Sent by the screen as it appears.
    case shownOn(ServerAddDevice)
    /// OK on a server type.
    case typePicked(ServerKind)
    /// A server type button got focus.
    case typeHovered(ServerKind)
    /// OK on a server in the list.
    case serverPicked(DiscoveredServer)
    /// OK on one of the Plex account's servers: its tick goes on or off.
    case serverToggled(DiscoveredServer)
    /// "Connect" under the Plex account's servers.
    case connectSelectedClicked
    /// "Enter an address" instead of picking a server.
    case enterAddressClicked
    case addressChanged(String)
    case connectClicked
    case methodPicked(SignInMethod)
    case nameChanged(String)
    case passwordChanged(String)
    case signInClicked
    case newCodeClicked
    /// The gear: the settings that need no account.
    case settingsClicked
    /// Back: one step back, or leave the screen from the first one.
    case backPressed
}
