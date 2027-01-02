/// Whose: an account on a server (its user id, or 'sub:<id>' for a sub account).
public struct AccountKey: Codable, Hashable, Sendable {
    public var baseUrl: String
    public var accountId: String

    public init(baseUrl: String, accountId: String) {
        self.baseUrl = baseUrl
        self.accountId = accountId
    }
}

/// What an account last picked for a title: `versionId` (the file: quality), the audio track
/// (`audioId`, and its `audioLanguage` for another version), and subtitles (`subtitleId`; nil:
/// off).
public struct StoredChoice: Codable, Hashable, Sendable {
    public var versionId: String?
    public var audioId: String?
    public var audioLanguage: String?
    public var subtitleId: String?
    public var subtitleLanguage: String?

    public init(
        versionId: String?,
        audioId: String?,
        audioLanguage: String?,
        subtitleId: String?,
        subtitleLanguage: String?,
    ) {
        self.versionId = versionId
        self.audioId = audioId
        self.audioLanguage = audioLanguage
        self.subtitleId = subtitleId
        self.subtitleLanguage = subtitleLanguage
    }
}

/// How far an account has watched a title: where it stopped (`positionMs`; 0 when done or not
/// started), whether it's watched, and how many times (`watches`).
public struct StoredProgress: Codable, Hashable, Sendable {
    public var itemId: String
    public var positionMs: Int64
    public var played: Bool
    public var updatedAtMillis: Int64
    public var watches: Int

    public init(
        itemId: String,
        positionMs: Int64,
        played: Bool,
        updatedAtMillis: Int64,
        watches: Int = 0,
    ) {
        self.itemId = itemId
        self.positionMs = positionMs
        self.played = played
        self.updatedAtMillis = updatedAtMillis
        self.watches = watches
    }
}

/// Each account's favourites, per-title picks and (a sub account's) watch progress, as rows.
public protocol AccountItemStore: Sendable {
    /// Newest first.
    func favorites(account: AccountKey) async throws -> [String]

    func setFavorite(account: AccountKey, itemId: String, favorite: Bool) async throws

    func choice(account: AccountKey, itemId: String) async throws -> StoredChoice?

    func saveChoice(account: AccountKey, itemId: String, choice: StoredChoice) async throws

    /// Everything the account has watched, by item id.
    func progress(account: AccountKey) async throws -> [String: StoredProgress]

    func saveProgress(account: AccountKey, itemId: String, positionMs: Int64, played: Bool)
        async throws

    /// Started and not finished, most recent first.
    func inProgress(account: AccountKey, limit: Int) async throws -> [StoredProgress]

    /// One more watch of `itemId` (its progress must be saved first).
    func addWatch(account: AccountKey, itemId: String) async throws

    /// Titles watched more than once, most recent first.
    func rewatched(account: AccountKey, limit: Int) async throws -> [String]
}
