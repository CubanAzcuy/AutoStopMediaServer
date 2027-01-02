import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `DisplaySettingsStore` on the app's SQLite database (DisplaySetting.sq).
@Instantiable(fulfillingAdditionalTypes: [DisplaySettingsStore.self])
public final class SqlDisplaySettingsStore: DisplaySettingsStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public var loadingStyle: AsyncStream<String?> {
        storageDatabase.observedValues { db in
            try DisplaySettingQueries.selectLoadingStyle().fetchOne(db)?.loadingStyle
        }
    }

    public func setLoadingStyle(_ code: String) async throws {
        try await storageDatabase.writer.write { db in
            try DisplaySettingQueries.saveLoadingStyle(db, loading_style: code)
        }
    }
}
