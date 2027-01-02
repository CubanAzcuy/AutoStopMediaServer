import CoreStorageImpl
import DataLibraryApi
import FeatureHomeImpl
import FeatureMainImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import IntegrationsCommonSenseImpl
import IntegrationsTraktImpl
import SafeDI
import SdkSession

/// What a web start outside this module runs: tests/web runs the presenters without screens. The
/// other platforms' starts only need `App`.
extension AppComponent {
    public var signIns: any SignInManager { signInManager }
    public var libraries: any LibraryProviders { libraryProviders }
    public var database: StorageDatabase { storageDatabase }

    public func serverAddScreen(_ key: ServerAdd) -> ServerAddPresenter {
        serverAddPresenter.instantiate(key)
    }

    public func homeScreen() -> HomePresenter { homePresenter.instantiate() }

    /// Whether each outside service has a key here: none is built in, so only what `ServiceKeys`
    /// answers.
    public var hasServiceKeys: [String: Bool] {
        [
            "gemini": geminiModel.canAnswer, "trakt": traktApi.configured,
            "apify": !commonSenseKeys.apifyToken.isEmpty,
            "email": emailSender.configured,
        ]
    }
}
