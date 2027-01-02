import CoreStorageApi
import SdkSession

/// Fetches Common Sense ratings for the signed-in user's library: every movie and show never looked
/// up, in one lookup that runs in the background. Each title is only ever looked up once (found or
/// not); `progress` follows along. One sync at a time.
public protocol CommonSenseSync: Sendable {
    var progress: SyncProgress { get }

    /// The current progress, then each new one.
    func observeProgress() -> AsyncStream<SyncProgress>

    /// Starts a sync, unless one is running.
    func start()

    /// Carries on a sync that was cut off (the app was closed); nothing when there is none. It
    /// never starts a new one.
    func resume()

    /// The last resort, by hand: links `itemId` to the review at `pageUrl` (a Common Sense URL the
    /// user found), read in the background. A page they chose is taken whatever its year.
    func linkPage(itemId: String, pageUrl: String)

    /// How reading the page last linked by hand for `itemId` is going, and every change to it.
    func pageLookup(itemId: String) -> AsyncStream<PageLookup>
}

/// Where reading a page linked by hand is.
public enum PageLookup: Equatable, Sendable {
    /// None linked (or it was replaced).
    case none
    case reading
    /// Read, and linked.
    case read
    case failed(reason: String)
}

/// Where a sync is.
public enum SyncProgress: Hashable, Sendable {
    case idle
    /// Going: `rated` of the `total` titles rated so far (0 total: still getting the library).
    case running(rated: Int, total: Int)
    /// Finished: `rated` newly rated of `total` looked up.
    case done(rated: Int, total: Int)
    case failed(reason: String)
}

/// Where a title stands on Common Sense.
public enum RatingState: Hashable, Sendable {
    /// Not asked about yet (the next sync will).
    case notLookedUp
    /// Looked up; no review found (link one by hand).
    case notFound
    case rated
}

/// One of the library's titles and its Common Sense rating (`age` and `reviewUrl` when `state` is
/// rated), its MPAA / TV rating, and the age set by hand when you disagree (`ownAge`: it wins).
public struct RatedTitle: Hashable, Sendable {
    public var itemId: String
    public var title: String
    public var year: Int?
    public var isShow: Bool
    public var state: RatingState
    public var age: Int?
    public var reviewUrl: String?
    public var officialRating: String?
    public var ownAge: Int?
    /// What it files under A–Z ("Godfather, The"): the list is in this order.
    public var sortName: String

    public init(
        itemId: String,
        title: String,
        year: Int?,
        isShow: Bool,
        state: RatingState,
        age: Int?,
        reviewUrl: String?,
        officialRating: String? = nil,
        ownAge: Int? = nil,
        sortName: String? = nil,
    ) {
        self.itemId = itemId
        self.title = title
        self.year = year
        self.isShow = isShow
        self.state = state
        self.age = age
        self.reviewUrl = reviewUrl
        self.officialRating = officialRating
        self.ownAge = ownAge
        self.sortName = sortName ?? title
    }
}

/// The titles' Common Sense ratings, for the signed-in owner's library.
public protocol CommonSenseRatings: Sendable {
    /// `itemId`'s review (the server's item id); nil while there's none. Updates when a sync finds
    /// one.
    func review(itemId: String) -> AsyncStream<CommonSenseReview?>

    /// Every saved movie and show with its rating, A–Z; updates as syncs and links land.
    func library() -> AsyncStream<[RatedTitle]>

    /// `itemId`'s age set by hand; nil while there's none. Updates when it's set or cleared.
    func ownAge(itemId: String) -> AsyncStream<Int?>

    /// Sets `itemId`'s age by hand (it wins over Common Sense and the rating); nil goes back to
    /// them.
    func setOwnAge(itemId: String, age: Int?) async throws
}

/// One session's Common Sense: its sync and its ratings.
public struct SessionCommonSense: Sendable {
    public var sync: any CommonSenseSync
    public var ratings: any CommonSenseRatings

    public init(sync: any CommonSenseSync, ratings: any CommonSenseRatings) {
        self.sync = sync
        self.ratings = ratings
    }
}

/// The session's `CommonSenseSync` and `CommonSenseRatings`. App-wide: ask with the signed-in
/// `SessionGraph`.
public protocol CommonSenseProviders: Sendable {
    func commonSense(for graph: SessionGraph) -> SessionCommonSense
}
