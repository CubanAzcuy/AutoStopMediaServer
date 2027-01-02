import CoreStorageApi
import SafeDI

/// `DeviceStore` in the browser's `localStorage`: this browser's own id.
@Instantiable(fulfillingAdditionalTypes: [DeviceStore.self])
public final class WebDeviceStore: DeviceStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    /// The database notes when each row was written; nothing reads that, so `now` is only here to
    /// be made as the database's store is.
    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
    }

    public func deviceId() throws -> String? {
        storageDatabase.value(.deviceId)
    }

    public func saveDeviceId(_ id: String) throws {
        try storageDatabase.change(.deviceId, empty: "") { saved in
            if saved.isEmpty { saved = id }
        }
    }
}
