/// A saved PIN: its hash and salt (hex). What they mean is data/account's.
public struct StoredPin: Codable, Hashable, Sendable {
    public var hash: String
    public var salt: String

    public init(hash: String, salt: String) {
        self.hash = hash
        self.salt = salt
    }
}

/// A sub account as saved: under `baseUrl` + `parentUserId`, its age limit (`maxAge`; nil: all),
/// PIN hash, its `look` ("full", "simple" or "grid") and whether it's `timed` (what they mean is
/// data/account's).
public struct StoredSubAccount: Codable, Hashable, Sendable {
    public var id: String
    public var baseUrl: String
    public var parentUserId: String
    public var name: String
    public var maxAge: Int?
    public var pin: StoredPin
    public var createdAtMillis: Int64
    public var lastUsedAtMillis: Int64
    public var look: String
    public var timed: Bool

    public init(
        id: String,
        baseUrl: String,
        parentUserId: String,
        name: String,
        maxAge: Int?,
        pin: StoredPin,
        createdAtMillis: Int64,
        lastUsedAtMillis: Int64,
        look: String = "simple",
        timed: Bool = false,
    ) {
        self.id = id
        self.baseUrl = baseUrl
        self.parentUserId = parentUserId
        self.name = name
        self.maxAge = maxAge
        self.pin = pin
        self.createdAtMillis = createdAtMillis
        self.lastUsedAtMillis = lastUsedAtMillis
        self.look = look
        self.timed = timed
    }
}

/// PINs and sub accounts, as rows: no hashing and no rules (those are data/account's). Removing a
/// server removes its rows (ServerStore.removeServer).
public protocol AccountLockStore: Sendable {
    func savePin(baseUrl: String, userId: String, pin: StoredPin) async throws

    func pin(baseUrl: String, userId: String) async throws -> StoredPin?

    /// `parentUserId`'s sub accounts, oldest first.
    func subAccounts(baseUrl: String, parentUserId: String) async throws -> [StoredSubAccount]

    func subAccount(id: String) async throws -> StoredSubAccount?

    func insertSubAccount(_ account: StoredSubAccount) async throws

    func setMaxAge(id: String, maxAge: Int?) async throws

    func setLook(id: String, look: String) async throws

    func setTimed(id: String, timed: Bool) async throws

    func touchSubAccount(id: String, atMillis: Int64) async throws

    /// Removes the sub account with its favourites, picks, watch progress and Trakt link.
    func deleteSubAccount(id: String) async throws
}
