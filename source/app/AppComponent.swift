import CorePresenter
import CoreStorageApi
import CoreStorageImpl
import DataAccountApi
import DataAccountImpl
import FeatureAccountsImpl
import FeatureHomeImpl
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

    // Each screen gets a new one when it opens.
    @Instantiated let startPresenter: Instantiator<StartPresenter>
    @Instantiated let accountsPresenter: Instantiator<AccountsPresenter>
    @Instantiated let serverAddPresenter: Instantiator<ServerAddPresenter>
    @Instantiated let homePresenter: Instantiator<HomePresenter>

    /// Holds what the screens on the back stack keep (`rememberRetained`). It is here because the app lives longer than an Android activity.
    let retained = SimpleViewModelStoreOwner()

    public init(appIdentity: AppIdentity, http: any HttpClient, databaseFile: DatabaseFile, storageDatabase: StorageDatabase,
                serverStore: any ServerStore, accountLockStore: any AccountLockStore, deviceStore: any DeviceStore, serverAuth: ServerAuth,
                deviceIdentity: DeviceIdentity, mediaApis: any MediaApis, signInManager: any SignInManager, completeSignIn: CompleteSignIn,
                accountClock: any AccountClock, pinAttempts: PinAttempts, accountRepository: any AccountRepository,
                subAccountRepository: any SubAccountRepository, startupCheck: any StartupCheck, startPresenter: Instantiator<StartPresenter>,
                accountsPresenter: Instantiator<AccountsPresenter>, serverAddPresenter: Instantiator<ServerAddPresenter>, homePresenter: Instantiator<HomePresenter>) {
        self.appIdentity = appIdentity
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
        self.homePresenter = homePresenter
    }
}
