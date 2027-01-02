import CoreBasics
import CoreStorageImpl
import SafeDI
import SwiftMultiplatformKeyValue
import SwiftMultiplatformKeyValueIndexedDB

/// What every `localStorage` key of the app starts with, since other pages of the same origin share
/// it.
private let browserStoragePrefix = "gives.robert.hourglass."

/// The stores' home in a browser: `localStorage` and IndexedDB, under the app's own name.
@Instantiable
extension StorageDatabase: Instantiable {
    public static func instantiate(databaseFile: DatabaseFile) -> StorageDatabase {
        StorageDatabase(
            databaseFile: databaseFile,
            small: BrowserKeyValueStore(prefix: browserStoragePrefix),
            records: IndexedDBRecordStore(name: databaseFile.path),
        )
    }
}
