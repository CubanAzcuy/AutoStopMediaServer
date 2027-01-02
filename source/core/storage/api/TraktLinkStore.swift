/// An account's Trakt sign-in: who (`username`), its tokens, and when the access token runs out.
public struct StoredTraktLink: Codable, Hashable, Sendable {
    public var username: String
    public var accessToken: String
    public var refreshToken: String
    public var expiresAtMillis: Int64

    public init(
        username: String,
        accessToken: String,
        refreshToken: String,
        expiresAtMillis: Int64,
    ) {
        self.username = username
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAtMillis = expiresAtMillis
    }
}

/// Each account's Trakt sign-in on this TV. Rows only; data/trakt decides what they mean.
public protocol TraktLinkStore: Sendable {
    /// `account`'s sign-in, and every change to it; nil: not linked.
    func link(account: AccountKey) -> AsyncStream<StoredTraktLink?>

    func save(account: AccountKey, link: StoredTraktLink) async throws

    func remove(account: AccountKey) async throws
}
