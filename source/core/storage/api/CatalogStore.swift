/// Whose library: a user on a server.
public struct LibraryOwner: Hashable, Sendable {
    public var baseUrl: String
    public var userId: String

    public init(baseUrl: String, userId: String) {
        self.baseUrl = baseUrl
        self.userId = userId
    }
}

/// What says how old a viewer should be for a saved title: its MPAA / TV rating, its Common Sense
/// age, and an age set by hand (`ownAge`).
public struct AgeFacts: Hashable, Sendable {
    public var officialRating: String?
    public var commonSenseAge: Int?
    public var ownAge: Int?

    public init(officialRating: String?, commonSenseAge: Int?, ownAge: Int? = nil) {
        self.officialRating = officialRating
        self.commonSenseAge = commonSenseAge
        self.ownAge = ownAge
    }
}

/// A movie or a show.
public enum CatalogKind: Codable, Hashable, Sendable { case movie, show }

/// A title in a user's library, as saved: enough to look it up and to show it.
public struct CatalogItem: Codable, Hashable, Sendable {
    /// The server's id.
    public var itemId: String
    public var kind: CatalogKind
    public var title: String
    public var sortName: String
    public var year: Int?
    public var overview: String?
    public var genres: [String]
    public var officialRating: String?
    public var posterUrl: String?
    /// Its length in milliseconds, when the server gave one.
    public var runtimeMs: Int64?

    public init(
        itemId: String,
        kind: CatalogKind,
        title: String,
        sortName: String,
        year: Int?,
        overview: String?,
        genres: [String],
        officialRating: String?,
        posterUrl: String?,
        runtimeMs: Int64? = nil,
    ) {
        self.itemId = itemId
        self.kind = kind
        self.title = title
        self.sortName = sortName
        self.year = year
        self.overview = overview
        self.genres = genres
        self.officialRating = officialRating
        self.posterUrl = posterUrl
        self.runtimeMs = runtimeMs
    }
}

/// Where a saved title stands on Common Sense: never `lookedUp`; looked up and not found (no
/// `reviewUrl`); or linked to the review at `reviewUrl`, which says `commonSenseAge`.
public struct CatalogRating: Hashable, Sendable {
    public var item: CatalogItem
    public var lookedUp: Bool
    public var reviewUrl: String?
    public var commonSenseAge: Int?
    public var ownAge: Int?

    public init(
        item: CatalogItem,
        lookedUp: Bool,
        reviewUrl: String?,
        commonSenseAge: Int?,
        ownAge: Int? = nil,
    ) {
        self.item = item
        self.lookedUp = lookedUp
        self.reviewUrl = reviewUrl
        self.commonSenseAge = commonSenseAge
        self.ownAge = ownAge
    }
}

/// The users' libraries and the Common Sense reviews linked to their titles. A review is saved once
/// (by its page) and linked per server, so the same film on two servers shares it.
public protocol CatalogStore: Sendable {
    /// Replaces `owner`'s saved `kind` titles with `items`: titles no longer on the server go.
    func saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: [CatalogItem]) async throws

    /// `owner`'s titles never looked up on Common Sense (found or not), A–Z.
    func notLookedUp(owner: LibraryOwner) async throws -> [CatalogItem]

    /// What a lookup on `baseUrl` found: `found` maps item ids to their reviews; `notFound` item
    /// ids were looked up and had none (they aren't asked about again).
    func saveCommonSense(baseUrl: String, found: [String: CommonSenseReview], notFound: [String])
        async throws

    /// The backup lookup's candidates: review pages that might be each item's (item id → page
    /// URLs). Replaces any saved for `baseUrl`.
    func saveCandidates(baseUrl: String, candidates: [String: [String]]) async throws

    /// The saved candidates for `baseUrl` (item id → page URLs).
    func candidates(baseUrl: String) async throws -> [String: [String]]

    func clearCandidates(baseUrl: String) async throws

    /// `owner`'s saved titles by item id (to check a page against the title it's for).
    func items(owner: LibraryOwner, itemIds: [String]) async throws -> [CatalogItem]

    /// `owner`'s saved titles' lengths in milliseconds, by item id (for timed sub accounts).
    func runtimes(owner: LibraryOwner) async throws -> [String: Int64]

    /// `owner`'s saved titles' age facts, by item id (for the sub accounts' age limit).
    func ageFacts(owner: LibraryOwner) async throws -> [String: AgeFacts]

    /// Every one of `owner`'s saved titles with where it stands on Common Sense, A–Z; updates as it
    /// changes.
    func observeRatings(owner: LibraryOwner) -> AsyncStream<[CatalogRating]>

    /// Sets `itemId`'s age by hand on `baseUrl` (it wins over Common Sense and the rating); nil
    /// clears it.
    func setOwnAge(baseUrl: String, itemId: String, age: Int?) async throws

    /// `itemId`'s age set by hand on `baseUrl`; nil while there's none.
    func observeOwnAge(baseUrl: String, itemId: String) -> AsyncStream<Int?>

    /// `itemId`'s review on `baseUrl`; nil while it has none. Updates when one is saved.
    func observeCommonSense(baseUrl: String, itemId: String) -> AsyncStream<CommonSenseReview?>
}
