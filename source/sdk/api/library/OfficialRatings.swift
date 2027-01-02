/// Each rating's age, by its name in capitals.
private let officialRatingAges: [String: Int] = [
    "TV-Y": 4,
    "G": 5, "TV-G": 5, "E": 5,
    "TV-Y7": 7, "TV-Y7-FV": 7,
    "PG": 10, "TV-PG": 10, "E10+": 10,
    "PG-13": 13, "T": 13,
    "TV-14": 14,
    "R": 17, "TV-MA": 17, "M": 17,
    "NC-17": 18, "AO": 18,
]

/// The age an MPAA or US TV rating stands for: the age from which it's meant to be fine without a
/// parent. Nil for ratings that don't say (NR, Unrated, other countries' ratings).
public func officialRatingAge(_ officialRating: String?) -> Int? {
    guard let officialRating else { return nil }
    var rating = officialRating.trimmed.uppercased()
    if rating.hasPrefix("US-") { rating.removeFirst(3) }
    return officialRatingAges[rating]
}

/// What a server is asked to stay within for an age limit: the US ratings up to one step above
/// `maxAge`. One step above because Common Sense (or your own age for a title) can call it younger
/// than its rating (a PG-13 it says is fine at 10); the app then filters exactly. Titles with no US
/// rating aren't excluded (Common Sense, or a review linked by hand, may still allow them).
public struct RatingCeiling: Hashable, Sendable, CustomStringConvertible {
    /// The age of the highest rating allowed.
    public let age: Int

    private init(age: Int) { self.age = age }

    /// Every US film and TV rating with its age, youngest first.
    private static let ratings: [(rating: String, age: Int)] = [
        ("TV-Y", 4),
        ("G", 5), ("TV-G", 5),
        ("TV-Y7", 7), ("TV-Y7-FV", 7),
        ("PG", 10), ("TV-PG", 10),
        ("PG-13", 13),
        ("TV-14", 14),
        ("R", 17), ("TV-MA", 17),
        ("NC-17", 18),
    ]

    /// The ages the ratings step through, youngest first.
    private static let steps = [4, 5, 7, 10, 13, 14, 17, 18]

    /// The highest rating at each step (what Jellyfin's maximum rating is given).
    private static let highestAtStep = [
        4: "TV-Y", 5: "TV-G", 7: "TV-Y7", 10: "PG", 13: "PG-13", 14: "TV-14", 17: "R", 18: "NC-17",
    ]

    /// The ceiling for `maxAge`; nil when it lets every rating through (17 and over).
    public static func forAge(_ maxAge: Int) -> RatingCeiling? {
        guard let step = steps.first(where: { $0 > maxAge }), step < steps[steps.count - 1] else {
            return nil
        }
        return RatingCeiling(age: step)
    }

    /// The highest rating allowed (for a server that takes a maximum: Jellyfin).
    public var highest: String { RatingCeiling.highestAtStep[age] ?? "" }

    /// The ratings above the ceiling (for a server that excludes a list: Plex).
    public var excluded: [String] { RatingCeiling.ratings.filter { $0.age > age }.map(\.rating) }

    public var description: String { "RatingCeiling(\(highest))" }
}
