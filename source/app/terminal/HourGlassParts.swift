import CoreHostApi
import DataLibraryApi
import FeatureAccountsImpl
import FeatureDetailsApi
import FeatureDetailsImpl
import FeatureLibraryImpl
import FeatureMainApi
import FeatureMainImpl
import FeaturePlayerImpl
import FeatureSearchImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import FeatureStartImpl
import SdkApi
import SdkSession

/// What the terminal's screens are made of: the app's presenters, as the app's own tree of dependencies makes them or as a test does with
/// servers that are not real, and the computer behind `CoreHostApi`'s protocols.
public struct HourGlassParts {
    public var signInManager: any SignInManager
    public var links: any LinkOpener
    public var start: () -> StartPresenter
    public var serverAdd: (ServerAdd) -> ServerAddPresenter
    public var accounts: () -> AccountsPresenter
    public var main: (Main) -> MainPresenter
    public var library: (LibraryType) -> LibraryPresenter
    public var details: (DetailsArguments) -> MovieDetailsPresenter
    public var search: () -> SearchPresenter
    public var player: (PlayerLaunch) -> PlayerPresenter
    /// The outside player and what must be finished before the command ends.
    public var playing: TerminalPlaying
    public var notices = TerminalNotices()

    public init(signInManager: any SignInManager, links: any LinkOpener, start: @escaping () -> StartPresenter,
                serverAdd: @escaping (ServerAdd) -> ServerAddPresenter, accounts: @escaping () -> AccountsPresenter,
                main: @escaping (Main) -> MainPresenter, library: @escaping (LibraryType) -> LibraryPresenter,
                details: @escaping (DetailsArguments) -> MovieDetailsPresenter, search: @escaping () -> SearchPresenter,
                player: @escaping (PlayerLaunch) -> PlayerPresenter,
                playing: TerminalPlaying) {
        self.signInManager = signInManager
        self.links = links
        self.start = start
        self.serverAdd = serverAdd
        self.accounts = accounts
        self.main = main
        self.library = library
        self.details = details
        self.search = search
        self.player = player
        self.playing = playing
    }
}

/// A title's links out of the app (a trailer hosted elsewhere), through the computer's browser.
struct BrowserLinks: ExternalLinks {
    let opener: any LinkOpener

    func open(_ url: String) -> Bool { opener.open(url) }
}

extension AppComponent {
    /// The app's own presenters for the terminal's screens.
    public func parts(host: HostComponent) -> HourGlassParts {
        HourGlassParts(signInManager: signInManager, links: host.links,
                       start: { [startPresenter] in startPresenter.instantiate() },
                       serverAdd: { [serverAddPresenter] in serverAddPresenter.instantiate($0) },
                       accounts: { [accountsPresenter] in accountsPresenter.instantiate() },
                       main: { [mainPresenter] in mainPresenter.instantiate($0) },
                       library: { [libraryPresenter] in libraryPresenter.instantiate($0) },
                       details: { [detailsPresenter] in detailsPresenter.instantiate($0) },
                       search: { [searchPresenter] in searchPresenter.instantiate() },
                       player: { [playerPresenter] in playerPresenter.instantiate($0) },
                       playing: TerminalPlaying(
                           engines: MpvEngines(programs: host.programs, processes: host.playerProcesses, channels: host.playerChannels,
                                               hints: host.installHints),
                           library: { [signInManager, libraryProviders] in signInManager.signedIn.map { libraryProviders.library(for: $0).repository } }))
    }
}
