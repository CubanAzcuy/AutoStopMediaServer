import CoreStorageApi
import SafeDI

/// `DisplaySettingsStore` in the browser's `localStorage`.
@Instantiable(fulfillingAdditionalTypes: [DisplaySettingsStore.self])
public final class WebDisplaySettingsStore: DisplaySettingsStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public var loadingStyle: AsyncStream<String?> {
        let database = storageDatabase
        return database.observedValues { database.value(.loadingStyle) }
    }

    public func setLoadingStyle(_ code: String) async throws {
        try storageDatabase.change(.loadingStyle, empty: "") { saved in saved = code }
    }
}
