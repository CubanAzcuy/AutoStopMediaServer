import CorePresenter
import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SdkApi
import SwiftMultiplatformNavigation

extension MainTab {
    /// The screen this tab opens.
    public var key: any NavKey {
        switch self {
            case .home: Home()
            case .movies: Movies()
            case .shows: Shows()
            case .search: Search()
        }
    }

    public var label: String {
        switch self {
            case .home: "Home"
            case .movies: "Movies"
            case .shows: "Shows"
            case .search: "Search"
        }
    }

    /// The tab `key` is the screen of; nil for anything else.
    public init?(key: AnyNavKey) {
        guard let tab = MainTab.allCases.first(where: { AnyNavKey($0.key) == key }) else {
            return nil
        }
        self = tab
    }
}

/// The shell's state.
public struct MainState: UiState {
    /// Which sign-in this is; nil until it is known. What is kept under the bar belongs to it.
    public var session: ObjectIdentifier?
    /// The signed-in server's kind, nil until known: the screens under the shell keep its colours.
    public var serverKind: ServerKind?
    /// The tab showing (the bottom of the shell's stack).
    public var selected: MainTab
    /// The bar's tabs, in order; none when `homeOnly`.
    public var tabs: [MainTab]
    /// A limited or timed sub account with the simple or grid look: Home only, no tabs.
    public var homeOnly: Bool
    /// Who's signed in, for the avatar at the bar's end; nil until known.
    public var account: MainAccount?
    /// The account menu's rows, in order; nil while it's closed.
    public var accountMenu: [AccountMenuRow]?
    /// A timed account asked to leave: are you sure? (Leaving ends its time.) Nil: not asking.
    public var leaveConfirm: LeaveConfirm?
    public var signingOut: Bool

    public init(
        session: ObjectIdentifier? = nil,
        serverKind: ServerKind? = nil,
        selected: MainTab = .home,
        tabs: [MainTab] = [],
        homeOnly: Bool = false,
        account: MainAccount? = nil,
        accountMenu: [AccountMenuRow]? = nil,
        leaveConfirm: LeaveConfirm? = nil,
        signingOut: Bool = false,
    ) {
        self.session = session
        self.serverKind = serverKind
        self.selected = selected
        self.tabs = tabs
        self.homeOnly = homeOnly
        self.account = account
        self.accountMenu = accountMenu
        self.leaveConfirm = leaveConfirm
        self.signingOut = signingOut
    }
}

/// Who is signed in, where. `id` picks the avatar's colour.
public struct MainAccount: Hashable, Sendable {
    public var id: String
    public var name: String
    public var serverName: String
    public var kind: ServerKind
    public var pictureUrl: String?

    public init(
        id: String,
        name: String,
        serverName: String,
        kind: ServerKind,
        pictureUrl: String? = nil,
    ) {
        self.id = id
        self.name = name
        self.serverName = serverName
        self.kind = kind
        self.pictureUrl = pictureUrl
    }
}

/// One row of the account menu.
public enum AccountMenuRow: Hashable, Sendable {
    /// The phone style's way into Settings (the TV style has a gear in the tray).
    case settings, switchAccount, signOut

    public var label: String {
        switch self {
            case .settings: "Settings"
            case .switchAccount: "Switch account"
            case .signOut: "Sign out"
        }
    }
}

/// "Are you sure?" before a timed account leaves: `title`, `message`.
public struct LeaveConfirm: Hashable, Sendable {
    public var title: String
    public var message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}

public enum MainEvent: UiEvent {
    /// The bottom of the shell's stack changed (a tab was opened, from the bar or any screen).
    case tabShown(MainTab)
    case tabSelected(MainTab)
    /// The avatar: opens the account menu.
    case accountClicked
    case menuDismissed
    /// The account menu's row, or the tray's gear.
    case settingsClicked
    case switchAccountClicked
    case signOutClicked
    /// Back from the top of Main: to the Accounts screen (a timed account is asked first).
    case left
    /// The answer to "are you sure?": `leave`, or stay.
    case leaveAnswered(leave: Bool)
    /// The TV style's search field opened (Search picked) or closed.
    case searchActiveChanged(Bool)
    /// What's in that field; `submitted` when search was pressed.
    case searchChanged(String, submitted: Bool)
}
