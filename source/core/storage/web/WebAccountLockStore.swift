import CoreStorageApi
import SafeDI

/// `AccountLockStore` in the browser. The PINs are hashed, but four digits are guessed at once from
/// the hash: whoever can read this browser's storage has them (and the access tokens beside them).
@Instantiable(fulfillingAdditionalTypes: [AccountLockStore.self])
public final class WebAccountLockStore: AccountLockStore, Instantiable {
    /// A sub account's id in `AccountKey`: 'sub:<id>'.
    private static let subAccountPrefix = "sub:"

    @Received let storageDatabase: StorageDatabase

    /// The database notes when each row was written; nothing reads that, so `now` is only here to
    /// be made as the database's store is.
    public init(
        storageDatabase: StorageDatabase,
        now: @escaping @Sendable () -> Int64 = currentTimeMillis,
    ) {
        self.storageDatabase = storageDatabase
    }

    public func savePin(baseUrl: String, userId: String, pin: StoredPin) async throws {
        try await storageDatabase.changeRecord(SharedRecord.pins.key, empty: [String: StoredPin]())
        { pins in pins[joined(baseUrl, userId)] = pin }
    }

    public func pin(baseUrl: String, userId: String) async throws -> StoredPin? {
        await storageDatabase.value(.pins, as: [String: StoredPin].self)?[joined(baseUrl, userId)]
    }

    public func subAccounts(baseUrl: String, parentUserId: String) async throws
        -> [StoredSubAccount]
    {
        await all().filter { $0.baseUrl == baseUrl && $0.parentUserId == parentUserId }
            .sorted { $0.createdAtMillis < $1.createdAtMillis }
    }

    public func subAccount(id: String) async throws -> StoredSubAccount? {
        await all().first { $0.id == id }
    }

    public func insertSubAccount(_ account: StoredSubAccount) async throws {
        let taken = Taken()
        try await storageDatabase.changeRecord(
            SharedRecord.subAccounts.key,
            empty: [StoredSubAccount](),
        ) { accounts in
            taken.already = accounts.contains { $0.id == account.id }
            if !taken.already { accounts.append(account) }
        }
        if taken.already { throw SubAccountExists() }
    }

    public func setMaxAge(id: String, maxAge: Int?) async throws {
        try await edit(id) { $0.maxAge = maxAge }
    }

    public func setLook(id: String, look: String) async throws {
        try await edit(id) { $0.look = look }
    }

    public func setTimed(id: String, timed: Bool) async throws {
        try await edit(id) { $0.timed = timed }
    }

    public func touchSubAccount(id: String, atMillis: Int64) async throws {
        try await edit(id) { $0.lastUsedAtMillis = atMillis }
    }

    public func deleteSubAccount(id: String) async throws {
        var changes = [
            StorageDatabase.edit(SharedRecord.subAccounts.key, empty: [StoredSubAccount]()) {
                accounts in
                accounts.removeAll { $0.id == id }
            }
        ]
        if let account = await all().first(where: { $0.id == id }) {
            let key = AccountKey(baseUrl: account.baseUrl, accountId: Self.subAccountPrefix + id)
            for table in ["favorites", "choices", "progress"] {
                changes.append(StorageDatabase.removal(WebAccountItemStore.key(table, key)))
            }
            changes.append(
                StorageDatabase.edit(
                    SharedRecord.traktLinks.key,
                    empty: [String: StoredTraktLink](),
                ) { links in
                    links[joined(key.baseUrl, key.accountId)] = nil
                }
            )
        }
        try await storageDatabase.write(changes)
    }

    private func all() async -> [StoredSubAccount] {
        await storageDatabase.value(.subAccounts) ?? []
    }

    private func edit(_ id: String, _ change: @escaping @Sendable (inout StoredSubAccount) -> Void)
        async throws
    {
        try await storageDatabase.changeRecord(
            SharedRecord.subAccounts.key,
            empty: [StoredSubAccount](),
        ) { accounts in
            guard let place = accounts.firstIndex(where: { $0.id == id }) else { return }
            change(&accounts[place])
        }
    }
}

/// Said from inside a change, which can't throw.
private final class Taken: @unchecked Sendable { var already = false }

struct SubAccountExists: Error, Equatable {}
