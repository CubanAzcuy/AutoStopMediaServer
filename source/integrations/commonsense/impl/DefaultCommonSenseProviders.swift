import CoreAiApi
import CoreStorageApi
import DataLibraryApi
import IntegrationsCommonSenseApi
import SafeDI
import SdkSession
import SwiftMultiplatformHttp

/// The session's `CommonSenseSync` and `CommonSenseRatings`, over one app-wide queue of work (so a
/// sync carries on when the account switches).
@Instantiable(fulfillingAdditionalTypes: [CommonSenseProviders.self])
public final class DefaultCommonSenseProviders: CommonSenseProviders, Instantiable, Sendable {
    @Received let libraryProviders: any LibraryProviders
    @Received let catalogStore: any CatalogStore
    @Received let http: any HttpClient
    @Received let languageModel: any LanguageModel
    @Received let commonSenseKeys: CommonSenseKeys
    @Received let commonSenseRunStore: any CommonSenseRunStore
    private let queue: CommonSenseWorkQueue

    public init(
        libraryProviders: any LibraryProviders,
        catalogStore: any CatalogStore,
        http: any HttpClient,
        languageModel: any LanguageModel,
        commonSenseKeys: CommonSenseKeys,
        commonSenseRunStore: any CommonSenseRunStore,
    ) {
        self.libraryProviders = libraryProviders
        self.catalogStore = catalogStore
        self.http = http
        self.languageModel = languageModel
        self.commonSenseKeys = commonSenseKeys
        self.commonSenseRunStore = commonSenseRunStore
        queue = CommonSenseWorkQueue(
            worker: CommonSenseWorker(
                catalog: catalogStore,
                commonSense: ApifyCommonSenseApi(http: http, keys: commonSenseKeys),
                model: languageModel,
                runStore: commonSenseRunStore,
            )
        )
    }

    public func commonSense(for graph: SessionGraph) -> SessionCommonSense {
        SessionCommonSense(
            sync: DefaultCommonSenseSync(
                library: libraryProviders.library(for: graph).repository,
                active: graph.active,
                queue: queue,
            ),
            ratings: DefaultCommonSenseRatings(active: graph.active, catalog: catalogStore),
        )
    }
}
