import CoreBasics
import CoreStorageApi
import DataLibraryApi
import SafeDI
import SdkApi
import SdkSession

/// The session's `LibraryRepository`, over the session's `LibraryApi` (a 401 from any call ends the
/// session). Every account gets the same rules; what differs is settings: the age limit (or none),
/// the time (or none), whose watching (the server's for the owner, this device's for a sub
/// account), whether it's linked to Trakt, and whether its lists are saved (the owner's).
@Instantiable(fulfillingAdditionalTypes: [LibraryProviders.self])
public final class DefaultLibraryProviders: LibraryProviders, Instantiable {
    /// What was made for one session.
    private struct Made: Sendable {
        weak var graph: SessionGraph?
        var library: SessionLibrary
    }

    @Received let signInManager: any SignInManager
    @Received let catalogStore: any CatalogStore
    @Received let accountItemStore: any AccountItemStore
    @Received let endingReportStore: any EndingReportStore
    @Received let traktSync: any TraktSync
    @Received let libraryClock: any LibraryClock

    private let made = Locked<Made?>(nil)

    public init(
        signInManager: any SignInManager,
        catalogStore: any CatalogStore,
        accountItemStore: any AccountItemStore,
        endingReportStore: any EndingReportStore,
        traktSync: any TraktSync,
        libraryClock: any LibraryClock,
    ) {
        self.signInManager = signInManager
        self.catalogStore = catalogStore
        self.accountItemStore = accountItemStore
        self.endingReportStore = endingReportStore
        self.traktSync = traktSync
        self.libraryClock = libraryClock
    }

    public func library(for graph: SessionGraph) -> SessionLibrary {
        made.withLock { made in
            if let made, made.graph === graph { return made.library }
            let library = makeLibrary(graph)
            made = Made(graph: graph, library: library)
            return library
        }
    }

    private func makeLibrary(_ graph: SessionGraph) -> SessionLibrary {
        let active = graph.active
        let server = graph.library
        let ageLimit = active.ageLimit
        // The ages and lengths come from the owner's saved library (a sub account's is its
        // parent's).
        let owner = LibraryOwner(baseUrl: active.baseUrl, userId: active.user?.id ?? "")
        let account = AccountKey(baseUrl: active.baseUrl, accountId: active.accountId)
        let saved = SavedCatalog(catalog: catalogStore, owner: owner)
        let clock = DefaultWatchClock(
            graph: graph,
            signInManager: signInManager,
            libraryClock: libraryClock,
        )
        let (watching, isOwner) = watching(for: active, server: server, account: account)
        let repository = DefaultLibraryRepository(
            server: server,
            age: AgeRule(saved: saved, maxAge: ageLimit),
            time: TimeRule(clock: clock, saved: saved),
            watching: watching,
            trakt: TraktStep(trakt: traktSync, account: account, server: server),
            clock: clock,
            // Links out of the app would slip past every limit: only the owner gets them.
            outsideLinks: isOwner,
            items: accountItemStore,
            account: account,
            catalogSaver: isOwner && active.user != nil
                ? CatalogSaver(catalog: catalogStore, owner: owner) : nil,
        )
        let endingReports = DefaultEndingReports(
            active: active,
            library: repository,
            store: endingReportStore,
            libraryClock: libraryClock,
        )
        return SessionLibrary(
            repository: repository,
            watchClock: clock,
            endingReports: endingReports,
        )
    }

    /// A sub account signs in as its parent: its watching is its own, on this device.
    private func watching(for active: AccountSession, server: any LibraryApi, account: AccountKey)
        -> (any Watching, isOwner: Bool)
    {
        switch active {
            case .owner: (ServerWatching(server: server), true)
            case .subAccount: (LocalWatching(items: accountItemStore, account: account), false)
        }
    }
}
