import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `DeviceStore` on the app's SQLite database (Device.sq).
@Instantiable(fulfillingAdditionalTypes: [DeviceStore.self])
public final class SqlDeviceStore: DeviceStore, Instantiable {
    @Received let storageDatabase: StorageDatabase
    private let now: @Sendable () -> Int64

    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
        self.now = now
    }

    public func deviceId() throws -> String? {
        try storageDatabase.writer.read { db in
            try DeviceQueries.selectDeviceId().fetchOne(db)?.deviceId
        }
    }

    public func saveDeviceId(_ id: String) throws {
        let time = now()
        try storageDatabase.writer.write { db in
            try DeviceQueries.insertDeviceId(db, device_id: id, created_at: time)
        }
    }
}
