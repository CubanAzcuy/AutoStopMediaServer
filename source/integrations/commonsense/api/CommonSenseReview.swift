import CoreStorageApi

// `CommonSenseReview`, `ContentArea` and `ContentAreaLevel` are CoreStorageApi's (the catalog store
// saves them).

/// Looking titles up on Common Sense Media. A lookup runs elsewhere (on Apify) and takes a while,
/// so it's started, checked now and then (each check has the reviews found so far), and stopped.
/// Every call throws when the service can't be reached or says no.
public protocol CommonSenseApi: Sendable {
    /// Starts looking up `titles` (any number) by Common Sense's search.
    func start(titles: [String]) async throws -> CommonSenseLookup

    /// Starts reading the review `pages` (Common Sense URLs) as they are: for titles the search
    /// misses. A URL that isn't a review page gives nothing.
    func startPages(pages: [String]) async throws -> CommonSenseLookup

    /// What `lookup` has found so far, and whether it's still going.
    func check(lookup: CommonSenseLookup) async throws -> LookupProgress

    /// Stops `lookup` (it can carry on after it has everything).
    func stop(lookup: CommonSenseLookup) async throws
}

/// A started lookup: `id` is the run, `resultsId` where its reviews go. Kept between checks.
public struct CommonSenseLookup: Equatable, Codable, Sendable {
    public var id: String
    public var resultsId: String

    public init(id: String, resultsId: String) {
        self.id = id
        self.resultsId = resultsId
    }
}

/// The reviews found so far (`matches`), and where the lookup is.
public struct LookupProgress: Equatable, Sendable {
    public var matches: [CommonSenseMatch]
    public var state: LookupState

    public init(matches: [CommonSenseMatch], state: LookupState) {
        self.matches = matches
        self.state = state
    }
}

public enum LookupState: Equatable, Sendable {
    case running
    /// Done: every title it could find is in.
    case finished
    /// Ended before it finished (failed, timed out, stopped by someone else): what's in is all
    /// there is.
    case endedEarly
}

/// A review, and the `query` (one of the titles asked for) it was found for.
public struct CommonSenseMatch: Equatable, Sendable {
    public var query: String
    public var review: CommonSenseReview

    public init(query: String, review: CommonSenseReview) {
        self.query = query
        self.review = review
    }
}
