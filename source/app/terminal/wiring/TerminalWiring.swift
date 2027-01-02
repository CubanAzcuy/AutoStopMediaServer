import CoreHostApi
import CoreOutsidePlayerMpv
import CoreTerminalUI
import FeatureAccountsImpl
import FeatureDetailsImpl
import FeatureLibraryImpl
import FeatureMainImpl
import FeaturePlayerImpl
import FeatureSearchImpl
import FeatureServerAddImpl
import FeatureStartImpl
import SafeDI

/// What the app hands its terminal screens: the makers of the presenters, as the app's own tree of
/// dependencies has them or as a test makes them over servers that are not real, and the three
/// things that belong to the whole command. Each route is given only what it needs of this
/// (`TerminalEntry`).
public struct TerminalWiring {
    public var start: Instantiator<StartPresenter>
    public var serverAdd: Instantiator<ServerAddPresenter>
    public var accounts: Instantiator<AccountsPresenter>
    public var main: Instantiator<MainPresenter>
    public var library: Instantiator<LibraryPresenter>
    public var details: Instantiator<MovieDetailsPresenter>
    public var search: Instantiator<SearchPresenter>
    public var player: Instantiator<PlayerPresenter>
    /// The computer's browser.
    public var links: any LinkOpener
    /// The outside player and what must be finished before the command ends.
    public var playing: TerminalPlaying
    public var notices = TerminalNotices()

    public init(
        start: Instantiator<StartPresenter>,
        serverAdd: Instantiator<ServerAddPresenter>,
        accounts: Instantiator<AccountsPresenter>,
        main: Instantiator<MainPresenter>,
        library: Instantiator<LibraryPresenter>,
        details: Instantiator<MovieDetailsPresenter>,
        search: Instantiator<SearchPresenter>,
        player: Instantiator<PlayerPresenter>,
        links: any LinkOpener,
        playing: TerminalPlaying,
    ) {
        self.start = start
        self.serverAdd = serverAdd
        self.accounts = accounts
        self.main = main
        self.library = library
        self.details = details
        self.search = search
        self.player = player
        self.links = links
        self.playing = playing
    }
}

extension AppComponent {
    /// The app's own presenters for the terminal's screens, with mpv on this computer (`host`) as
    /// the player.
    public func terminalWiring(host: HostComponent) -> TerminalWiring {
        // The wrong PIN tries outlive the command, in its own folder; the app keeps them in memory.
        let accounts = PinTriesKept(
            accountRepository,
            attempts: pinAttempts,
            file: TerminalData.pinTriesFile,
        )
        return TerminalWiring(
            start: startPresenter,
            serverAdd: serverAddPresenter,
            accounts: Instantiator { [signInManager] in
                AccountsPresenter(accountRepository: accounts, signInManager: signInManager)
            },
            main: mainPresenter,
            library: libraryPresenter,
            details: detailsPresenter,
            search: searchPresenter,
            player: playerPresenter,
            links: host.links,
            playing: TerminalPlaying(
                engines: MpvEngines(
                    programs: host.programs,
                    processes: host.playerProcesses,
                    channels: host.playerChannels,
                    hints: host.installHints,
                ),
                library: { [signInManager, libraryProviders] in
                    signInManager.signedIn.map { libraryProviders.library(for: $0).repository }
                },
            ),
        )
    }
}
