import CoreAiApi
import CoreAiImpl
import CorePresenter
import CoreStorageApi
import CoreStorageImpl
import DataAccountApi
import DataAccountImpl
import DataLibraryApi
import DataLibraryImpl
import FeatureAccountsImpl
import FeatureDetailsImpl
import FeatureHomeImpl
import FeatureLibraryImpl
import FeatureMainImpl
import FeatureSearchImpl
import FeaturePlayerImpl
import FeatureServerAddImpl
import FeatureStartImpl
import SafeDI
import SdkSession
import SwiftMultiplatformHttp
import SwiftMultiplatformRuntime

/// The root of the app's dependencies: what is here, everything below can receive. SafeDI writes `init()`, which makes them all, and the build
/// fails when something is missing. Each platform's start makes one.
@Instantiable(isRoot: true)
public final class AppComponent: Instantiable {
    @Instantiated let appIdentity: AppIdentity
    @Instantiated let devicePlayback: DevicePlayback
    @Instantiated(fulfilledByType: "PlatformHttp") let http: any HttpClient
    @Instantiated let databaseFile: DatabaseFile
    @Instantiated let storageDatabase: StorageDatabase
    @Instantiated(fulfilledByType: "SqlServerStore") let serverStore: any ServerStore
    @Instantiated(fulfilledByType: "SqlAccountLockStore") let accountLockStore: any AccountLockStore
    @Instantiated(fulfilledByType: "SqlDeviceStore") let deviceStore: any DeviceStore
    @Instantiated let serverAuth: ServerAuth
    @Instantiated let deviceIdentity: DeviceIdentity
    @Instantiated(fulfilledByType: "DefaultMediaApis") let mediaApis: any MediaApis
    @Instantiated(fulfilledByType: "DefaultSignInManager") let signInManager: any SignInManager
    @Instantiated let completeSignIn: CompleteSignIn
    @Instantiated(fulfilledByType: "SystemAccountClock") let accountClock: any AccountClock
    @Instantiated let pinAttempts: PinAttempts
    @Instantiated(fulfilledByType: "DefaultAccountRepository") let accountRepository: any AccountRepository
    @Instantiated(fulfilledByType: "DefaultSubAccountRepository") let subAccountRepository: any SubAccountRepository
    @Instantiated(fulfilledByType: "SavedSessionCheck") let startupCheck: any StartupCheck
    @Instantiated(fulfilledByType: "SqlCatalogStore") let catalogStore: any CatalogStore
    @Instantiated(fulfilledByType: "SqlAccountItemStore") let accountItemStore: any AccountItemStore
    @Instantiated(fulfilledByType: "SqlEndingReportStore") let endingReportStore: any EndingReportStore
    @Instantiated(fulfilledByType: "NoTraktSync") let traktSync: any TraktSync
    @Instantiated(fulfilledByType: "SystemLibraryClock") let libraryClock: any LibraryClock
    @Instantiated(fulfilledByType: "DefaultLibraryProviders") let libraryProviders: any LibraryProviders

    // The AI that names titles from a description, for Search.
    @Instantiated let geminiModel: GeminiModel
    @Instantiated(fulfilledByType: "RankedLanguageModels") let languageModel: any LanguageModel
    @Instantiated let searchPresenter: Instantiator<SearchPresenter>
    @Instantiated let gridSearchPresenter: Instantiator<GridSearchPresenter>

    // Each screen gets a new one when it opens.
    @Instantiated let startPresenter: Instantiator<StartPresenter>
    @Instantiated let accountsPresenter: Instantiator<AccountsPresenter>
    @Instantiated let serverAddPresenter: Instantiator<ServerAddPresenter>
    @Instantiated let mainPresenter: Instantiator<MainPresenter>
    @Instantiated let homePresenter: Instantiator<HomePresenter>
    @Instantiated let libraryPresenter: Instantiator<LibraryPresenter>
    @Instantiated let detailsPresenter: Instantiator<MovieDetailsPresenter>
    @Instantiated let overviewPresenter: Instantiator<TitleOverviewPresenter>
    @Instantiated let playerPresenter: Instantiator<PlayerPresenter>

    /// Holds what the screens on the back stack keep (`rememberRetained`). It is here because the app lives longer than an Android activity.
    let retained = SimpleViewModelStoreOwner()

    public init(appIdentity: AppIdentity, devicePlayback: DevicePlayback, http: any HttpClient, databaseFile: DatabaseFile, storageDatabase: StorageDatabase,
                serverStore: any ServerStore, accountLockStore: any AccountLockStore, deviceStore: any DeviceStore, serverAuth: ServerAuth,
                deviceIdentity: DeviceIdentity, mediaApis: any MediaApis, signInManager: any SignInManager, completeSignIn: CompleteSignIn,
                accountClock: any AccountClock, pinAttempts: PinAttempts, accountRepository: any AccountRepository,
                subAccountRepository: any SubAccountRepository, startupCheck: any StartupCheck, startPresenter: Instantiator<StartPresenter>,
                accountsPresenter: Instantiator<AccountsPresenter>, serverAddPresenter: Instantiator<ServerAddPresenter>, catalogStore: any CatalogStore, accountItemStore: any AccountItemStore,
                endingReportStore: any EndingReportStore, traktSync: any TraktSync, libraryClock: any LibraryClock,
                libraryProviders: any LibraryProviders, mainPresenter: Instantiator<MainPresenter>, homePresenter: Instantiator<HomePresenter>,
                libraryPresenter: Instantiator<LibraryPresenter>, detailsPresenter: Instantiator<MovieDetailsPresenter>,
                overviewPresenter: Instantiator<TitleOverviewPresenter>, geminiModel: GeminiModel, languageModel: any LanguageModel,
                searchPresenter: Instantiator<SearchPresenter>, gridSearchPresenter: Instantiator<GridSearchPresenter>,
                playerPresenter: Instantiator<PlayerPresenter>) {
        self.appIdentity = appIdentity
        self.devicePlayback = devicePlayback
        self.http = http
        self.databaseFile = databaseFile
        self.storageDatabase = storageDatabase
        self.serverStore = serverStore
        self.accountLockStore = accountLockStore
        self.deviceStore = deviceStore
        self.serverAuth = serverAuth
        self.deviceIdentity = deviceIdentity
        self.mediaApis = mediaApis
        self.signInManager = signInManager
        self.completeSignIn = completeSignIn
        self.accountClock = accountClock
        self.pinAttempts = pinAttempts
        self.accountRepository = accountRepository
        self.subAccountRepository = subAccountRepository
        self.startupCheck = startupCheck
        self.startPresenter = startPresenter
        self.accountsPresenter = accountsPresenter
        self.serverAddPresenter = serverAddPresenter
        self.catalogStore = catalogStore
        self.accountItemStore = accountItemStore
        self.endingReportStore = endingReportStore
        self.traktSync = traktSync
        self.libraryClock = libraryClock
        self.libraryProviders = libraryProviders
        self.mainPresenter = mainPresenter
        self.homePresenter = homePresenter
        self.libraryPresenter = libraryPresenter
        self.detailsPresenter = detailsPresenter
        self.overviewPresenter = overviewPresenter
        self.geminiModel = geminiModel
        self.languageModel = languageModel
        self.searchPresenter = searchPresenter
        self.gridSearchPresenter = gridSearchPresenter
        self.playerPresenter = playerPresenter
        installSignedPictures(serverAuth, http: http)
    }
}
