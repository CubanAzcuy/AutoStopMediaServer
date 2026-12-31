import CoreStorageImpl
import IntegrationsCommonSenseImpl
import SafeDI

/// The unfinished Common Sense lookups are noted in this browser.
@Instantiable(fulfillingAdditionalTypes: [CommonSenseRunStore.self])
public struct BrowserCommonSenseRunStore: CommonSenseRunStore, Instantiable {
    @Received private let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public func record(work: String) async -> String? {
        await storageDatabase.note(work)
    }

    public func setRecord(_ record: String?, work: String) async throws {
        try await storageDatabase.setNote(record, work)
    }
}
