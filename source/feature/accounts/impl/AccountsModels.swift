import CorePresenter
import CoreUILogic
import SdkApi

/// The accounts list once it's read (`loadingMessage` until then): one row per saved user on a
/// saved server, each followed by its sub accounts, servers with no one saved as a row of their
/// own, then Add server. `pinPrompt`: asking for a PIN before signing in; nil otherwise.
public struct AccountsState: UiState {
    public var loadingMessage: LoadingMessage?
    /// OK on a row: sign in (asking for its PIN first, when it has one; with no user, sign someone
    /// in to that server).
    public var rows: [AccountRow] = []
    public var pinPrompt: PinPrompt?
    /// A timed sub account, PIN right: how long it may watch.
    public var timePicker: TimePicker?
    /// Why the last session ended ("Time's up") or what just failed, under the title.
    public var notice: String?

    public init(
        loadingMessage: LoadingMessage? = nil,
        rows: [AccountRow] = [],
        pinPrompt: PinPrompt? = nil,
        timePicker: TimePicker? = nil,
        notice: String? = nil,
    ) {
        self.loadingMessage = loadingMessage
        self.rows = rows
        self.pinPrompt = pinPrompt
        self.timePicker = timePicker
        self.notice = notice
    }
}

/// Picking how long a timed sub account may watch: `title` and the `options`.
public struct TimePicker: Hashable, Sendable {
    public var title: String
    public var options: [TimeOption]
}

/// One length of time: `label` ("1 hour") and its `minutes`.
public struct TimeOption: Hashable, Sendable {
    public var label: String
    public var minutes: Int
}

/// One row: the server (`kind` and `serverName`) and, under it, the user (`user`; nil when the
/// server has no one saved: the row then signs someone in). A sub account's row has `subAccount`.
/// `signedIn`: the account in use. `locked`: signing in asks for a PIN.
public struct AccountRow: Hashable, Sendable {
    public var baseUrl: String
    public var kind: ServerKind
    public var serverName: String
    public var user: AccountUser?
    public var subAccount: SubAccountRow?
    public var signedIn: Bool
    public var locked: Bool
}

/// A sub account under the row's user: its name, and its mode and age limit (`ageLabel`: "Simple ·
/// Timed · Up to age 8"). `timed`: signing in asks how long it may watch.
public struct SubAccountRow: Hashable, Sendable {
    public var id: String
    public var name: String
    public var ageLabel: String
    public var timed: Bool = false
}

/// A saved user as the row draws them.
public struct AccountUser: Hashable, Sendable {
    public var userId: String
    public var name: String
    public var imageUrl: String?
}

/// Asking for a PIN: `title` ("Enter Alex's PIN"), `message` (why it's asked, or why the last try
/// failed).
public struct PinPrompt: Hashable, Sendable {
    public var title: String
    public var message: String?
}

/// Events carry ids; the presenter looks up the saved server, user and sub account.
public enum AccountsEvent: UiEvent {
    case accountClicked(baseUrl: String, userId: String?, subAccountId: String?)
    case pinEntered(String)
    case pinCancelled
    case timePicked(minutes: Int)
    case addServerClicked
    case backPressed
}
