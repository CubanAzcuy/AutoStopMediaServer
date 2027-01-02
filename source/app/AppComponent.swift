import CoreAiApi
import CoreAiImpl
import CorePresenter
import CoreStorageApi
import CoreStorageImpl
import DataAccountApi
import DataAccountImpl
import DataEmailApi
import DataEmailImpl
import DataLibraryApi
import DataLibraryImpl
import FeatureAccountsImpl
import FeatureCommonSenseImpl
import FeatureDetailsImpl
import FeatureHomeImpl
import FeatureLibraryImpl
import FeatureMainImpl
import FeatureMusicImpl
import FeaturePlayerImpl
import FeatureSearchImpl
import FeatureServerAddImpl
import FeatureSettingsImpl
import FeatureStartImpl
import IntegrationsCommonSenseApi
import IntegrationsCommonSenseImpl
import IntegrationsTraktApi
import IntegrationsTraktImpl
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformHttp
import SwiftMultiplatformRuntime

/// The root of the app's dependencies: what is here, everything below can receive. SafeDI writes
/// `init()`, which makes them all, and the build fails when something is missing. Each platform's
/// start makes one.
@Instantiable(isRoot: true)
public final class AppComponent: Instantiable {
    @Instantiated let appIdentity: AppIdentity
    @Instantiated let devicePlayback: DevicePlayback
    @Instantiated let serverAddressRules: any ServerAddressRules
    @Instantiated let signOutCleanup: any SignOutCleanup
    @Instantiated(fulfilledByType: "AppHttp") let http: any HttpClient
    @Instantiated let databaseFile: DatabaseFile
    @Instantiated let storageDatabase: StorageDatabase
    @Instantiated let serverStore: any ServerStore
    @Instantiated let accountLockStore: any AccountLockStore
    @Instantiated let deviceStore: any DeviceStore
    @Instantiated let serverAuth: ServerAuth
    @Instantiated let deviceIdentity: DeviceIdentity
    @Instantiated(fulfilledByType: "DefaultMediaApis") let mediaApis: any MediaApis
    @Instantiated(fulfilledByType: "DefaultSignInManager") let signInManager: any SignInManager
    @Instantiated let completeSignIn: CompleteSignIn
    @Instantiated(fulfilledByType: "SystemAccountClock") let accountClock: any AccountClock
    @Instantiated let pinAttempts: PinAttempts
    @Instantiated(fulfilledByType: "DefaultAccountRepository") let accountRepository:
        any AccountRepository
    @Instantiated(fulfilledByType: "DefaultSubAccountRepository") let subAccountRepository:
        any SubAccountRepository
    @Instantiated(fulfilledByType: "SavedSessionCheck") let startupCheck: any StartupCheck
    @Instantiated let catalogStore: any CatalogStore
    @Instantiated let accountItemStore: any AccountItemStore
    @Instantiated let endingReportStore: any EndingReportStore
    // Trakt: one object is both what the library tells and where accounts are linked.
    @Instantiated let traktKeys: TraktKeys
    @Instantiated(fulfilledByType: "TraktClient") let traktApi: any TraktApi
    @Instantiated let traktLinkStore: any TraktLinkStore
    @Instantiated let defaultTrakt: DefaultTrakt
    @Received(fulfilledByDependencyNamed: "defaultTrakt", ofType: DefaultTrakt.self) let traktSync:
        any TraktSync
    @Received(fulfilledByDependencyNamed: "defaultTrakt", ofType: DefaultTrakt.self)
    let traktAccounts: any TraktAccounts
    @Instantiated(fulfilledByType: "SystemLibraryClock") let libraryClock: any LibraryClock
    @Instantiated(fulfilledByType: "DefaultLibraryProviders") let libraryProviders:
        any LibraryProviders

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
    @Instantiated let musicPresenter: Instantiator<MusicPresenter>

    // The bad ending reports, emailed through Gmail when the build has an address and an app
    // password.
    @Instantiated let emailKeys: EmailKeys
    @Instantiated(fulfilledByType: "SecureMailConnector") let mailConnector: any MailConnector
    @Instantiated(fulfilledByType: "GmailSender") let emailSender: any EmailSender
    @Instantiated(fulfilledByType: "DefaultEndingReportEmails") let endingReportEmails:
        any EndingReportEmails

    // Common Sense ratings.
    @Instantiated let commonSenseKeys: CommonSenseKeys
    @Instantiated let commonSenseRunStore: any CommonSenseRunStore
    @Instantiated(fulfilledByType: "DefaultCommonSenseProviders") let commonSenseProviders:
        any CommonSenseProviders
    @Instantiated let commonSensePresenter: Instantiator<CommonSensePresenter>

    // Settings, and what it opens.
    @Instantiated let displaySettings: any DisplaySettingsStore
    @Instantiated(fulfilledByType: "AppSettingsConnections") let settingsConnections:
        any SettingsConnections
    @Instantiated let settingsPresenter: Instantiator<SettingsPresenter>
    @Instantiated let parentalPresenter: Instantiator<ParentalPresenter>

    /// Holds what the screens on the back stack keep (`rememberRetained`). It is here because the
    /// app lives longer than an Android activity.
    let retained = SimpleViewModelStoreOwner()

    // One line per instantiated property: SafeDI needs this memberwise initializer.
    // swiftlint:disable function_body_length
    public init(
        appIdentity: AppIdentity,
        devicePlayback: DevicePlayback,
        serverAddressRules: any ServerAddressRules,
        signOutCleanup: any SignOutCleanup,
        http: any HttpClient,
        databaseFile: DatabaseFile,
        storageDatabase: StorageDatabase,
        serverStore: any ServerStore,
        accountLockStore: any AccountLockStore,
        deviceStore: any DeviceStore,
        serverAuth: ServerAuth,
        deviceIdentity: DeviceIdentity,
        mediaApis: any MediaApis,
        signInManager: any SignInManager,
        completeSignIn: CompleteSignIn,
        accountClock: any AccountClock,
        pinAttempts: PinAttempts,
        accountRepository: any AccountRepository,
        subAccountRepository: any SubAccountRepository,
        startupCheck: any StartupCheck,
        startPresenter: Instantiator<StartPresenter>,
        accountsPresenter: Instantiator<AccountsPresenter>,
        serverAddPresenter: Instantiator<ServerAddPresenter>,
        catalogStore: any CatalogStore,
        accountItemStore: any AccountItemStore,
        endingReportStore: any EndingReportStore,
        traktKeys: TraktKeys,
        traktApi: any TraktApi,
        traktLinkStore: any TraktLinkStore,
        defaultTrakt: DefaultTrakt,
        traktSync: any TraktSync,
        traktAccounts: any TraktAccounts,
        libraryClock: any LibraryClock,
        libraryProviders: any LibraryProviders,
        mainPresenter: Instantiator<MainPresenter>,
        homePresenter: Instantiator<HomePresenter>,
        libraryPresenter: Instantiator<LibraryPresenter>,
        detailsPresenter: Instantiator<MovieDetailsPresenter>,
        overviewPresenter: Instantiator<TitleOverviewPresenter>,
        geminiModel: GeminiModel,
        languageModel: any LanguageModel,
        searchPresenter: Instantiator<SearchPresenter>,
        gridSearchPresenter: Instantiator<GridSearchPresenter>,
        playerPresenter: Instantiator<PlayerPresenter>,
        musicPresenter: Instantiator<MusicPresenter>,
        emailKeys: EmailKeys,
        mailConnector: any MailConnector,
        emailSender: any EmailSender,
        endingReportEmails: any EndingReportEmails,
        commonSenseKeys: CommonSenseKeys,
        commonSenseRunStore: any CommonSenseRunStore,
        commonSenseProviders: any CommonSenseProviders,
        commonSensePresenter: Instantiator<CommonSensePresenter>,
        displaySettings: any DisplaySettingsStore,
        settingsConnections: any SettingsConnections,
        settingsPresenter: Instantiator<SettingsPresenter>,
        parentalPresenter: Instantiator<ParentalPresenter>,
    ) {
        self.appIdentity = appIdentity
        self.devicePlayback = devicePlayback
        self.serverAddressRules = serverAddressRules
        self.signOutCleanup = signOutCleanup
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
        self.traktKeys = traktKeys
        self.traktApi = traktApi
        self.traktLinkStore = traktLinkStore
        self.defaultTrakt = defaultTrakt
        self.traktSync = traktSync
        self.traktAccounts = traktAccounts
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
        self.musicPresenter = musicPresenter
        self.emailKeys = emailKeys
        self.mailConnector = mailConnector
        self.emailSender = emailSender
        self.endingReportEmails = endingReportEmails
        self.commonSenseKeys = commonSenseKeys
        self.commonSenseRunStore = commonSenseRunStore
        self.commonSenseProviders = commonSenseProviders
        self.commonSensePresenter = commonSensePresenter
        self.displaySettings = displaySettings
        self.settingsConnections = settingsConnections
        self.settingsPresenter = settingsPresenter
        self.parentalPresenter = parentalPresenter
        installSignedPictures(serverAuth, http: http)
    }
    // swiftlint:enable function_body_length
}
