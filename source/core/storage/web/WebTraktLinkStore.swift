import CoreStorageApi
import SafeDI

/// `TraktLinkStore` in the browser: Trakt's tokens as they are, as the server sign-ins are.
@Instantiable(fulfillingAdditionalTypes: [TraktLinkStore.self])
public final class WebTraktLinkStore: TraktLinkStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public func link(account: AccountKey) -> AsyncStream<StoredTraktLink?> {
        let database = storageDatabase
        return database.observedValues {
            await database.value(.traktLinks, as: [String: StoredTraktLink].self)?[
                joined(account.baseUrl, account.accountId)
            ]
        }
    }

    public func save(account: AccountKey, link: StoredTraktLink) async throws {
        try await storageDatabase.changeRecord(
            SharedRecord.traktLinks.key,
            empty: [String: StoredTraktLink](),
        ) { links in
            links[joined(account.baseUrl, account.accountId)] = link
        }
    }

    public func remove(account: AccountKey) async throws {
        try await storageDatabase.changeRecord(
            SharedRecord.traktLinks.key,
            empty: [String: StoredTraktLink](),
        ) { links in
            links[joined(account.baseUrl, account.accountId)] = nil
        }
    }
}
