import CoreStorageApi
import DataAccountApi
import SafeDI
import SdkApi
import SdkSession

/// `SubAccountRepository` for the signed-in session's owner, whoever that is at each call; PINs
/// hashed with `PinHasher`.
@Instantiable(fulfillingAdditionalTypes: [SubAccountRepository.self])
public final class DefaultSubAccountRepository: SubAccountRepository, Instantiable {
    /// Whose PIN and sub accounts: the signed-in owner.
    private struct Owner {
        var baseUrl: String
        var userId: String

        var key: AccountKey { AccountKey(baseUrl: baseUrl, accountId: userId) }
    }

    @Received let signInManager: any SignInManager
    @Received let accountLockStore: any AccountLockStore
    /// The owner's PIN is guessed against the same count here as at sign-in.
    @Received let pinAttempts: PinAttempts
    @Received let accountClock: any AccountClock

    public init(
        signInManager: any SignInManager,
        accountLockStore: any AccountLockStore,
        pinAttempts: PinAttempts,
        accountClock: any AccountClock,
    ) {
        self.signInManager = signInManager
        self.accountLockStore = accountLockStore
        self.pinAttempts = pinAttempts
        self.accountClock = accountClock
    }

    public var canManage: Bool { currentOwner != nil }

    /// Nil when nobody is signed in, or a sub account is.
    private var currentOwner: Owner? {
        guard case .owner(let owner) = signInManager.signedIn?.active, let user = owner.session.user
        else { return nil }
        return Owner(baseUrl: owner.session.baseUrl, userId: user.id)
    }

    public func hasPin() async throws -> Bool {
        guard let owner = currentOwner else { return false }
        return try await accountLockStore.pin(baseUrl: owner.baseUrl, userId: owner.userId) != nil
    }

    public func checkPin(_ pin: String) async throws -> Bool {
        let owner = try requireOwner()
        guard
            let saved = try await accountLockStore.pin(
                baseUrl: owner.baseUrl,
                userId: owner.userId,
            )
        else { return true }
        let attempt = pinAttempts.attempt(owner.key) {
            PinHasher.matches(pin, salt: saved.salt, expectedHash: saved.hash)
        }
        return attempt == .right
    }

    public func pinLockedFor() -> Duration? {
        currentOwner.flatMap { pinAttempts.lockedFor($0.key) }
    }

    public func setPin(_ pin: String) async throws {
        let owner = try requireOwner()
        try await accountLockStore.savePin(
            baseUrl: owner.baseUrl,
            userId: owner.userId,
            pin: try hashed(pin),
        )
    }

    public func subAccounts() async throws -> [SubAccount] {
        guard let owner = currentOwner else { return [] }
        return
            try await accountLockStore.subAccounts(
                baseUrl: owner.baseUrl,
                parentUserId: owner.userId,
            )
            .map { $0.toSubAccount() }
    }

    public func addSubAccount(
        name: String,
        pin: String,
        maxAge: Int?,
        look: SubAccountLook,
        timed: Bool,
    ) async throws -> SubAccount {
        let owner = try requireOwner()
        guard try await accountLockStore.pin(baseUrl: owner.baseUrl, userId: owner.userId) != nil
        else { throw SubAccountError.ownerNeedsPin }
        let trimmedName = String(
            name.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed()
        )
        guard !trimmedName.isEmpty else { throw SubAccountError.missingName }
        let now = accountClock.nowMillis()
        let stored = StoredSubAccount(
            id: randomUUIDString(),
            baseUrl: owner.baseUrl,
            parentUserId: owner.userId,
            name: trimmedName,
            maxAge: maxAge,
            pin: try hashed(pin),
            createdAtMillis: now,
            lastUsedAtMillis: now,
            look: look.rawValue,
            timed: timed,
        )
        try await accountLockStore.insertSubAccount(stored)
        return stored.toSubAccount()
    }

    public func setMaxAge(id: String, maxAge: Int?) async throws {
        try await requireOwnedAccount(id)
        try await accountLockStore.setMaxAge(id: id, maxAge: maxAge)
    }

    public func setLook(id: String, look: SubAccountLook) async throws {
        try await requireOwnedAccount(id)
        try await accountLockStore.setLook(id: id, look: look.rawValue)
    }

    public func setTimed(id: String, timed: Bool) async throws {
        try await requireOwnedAccount(id)
        try await accountLockStore.setTimed(id: id, timed: timed)
    }

    public func remove(id: String) async throws {
        try await requireOwnedAccount(id)
        try await accountLockStore.deleteSubAccount(id: id)
    }

    private func requireOwner() throws -> Owner {
        guard let owner = currentOwner else { throw SubAccountError.notOwner }
        return owner
    }

    /// `id`, checked to be one of the owner's.
    private func requireOwnedAccount(_ id: String) async throws {
        let owner = try requireOwner()
        guard let account = try await accountLockStore.subAccount(id: id),
            account.baseUrl == owner.baseUrl,
            account.parentUserId == owner.userId
        else { throw SubAccountError.notOwnersSubAccount }
    }

    private func hashed(_ pin: String) throws -> StoredPin {
        try PinHasher.requireValid(pin)
        let salt = PinHasher.newSalt()
        return StoredPin(hash: PinHasher.hash(pin, salt: salt), salt: salt)
    }
}
