/// Common Sense Media's review of a movie or show. `url` is its page and identifies it. Ratings are
/// 0–5 (nil when the page has none); `ageRecommendation` is the age it suits from ("6" = 6+).
///
/// In Kotlin this is in integrations/commonsense/api. It is here until that module is ported,
/// because `CatalogStore` needs it.
public struct CommonSenseReview: Codable, Hashable, Sendable {
    public var url: String
    public var title: String
    public var year: Int?
    public var mediaType: String?
    public var ageRecommendation: Int?
    /// The MPAA or TV rating ("PG", "TV-Y").
    public var officialRating: String?
    public var overallRating: Int?
    public var parentsSay: Int?
    public var kidsSay: Int?
    /// The one-line verdict ("Growing up is emotional in thoughtful sequel; some peril.").
    public var verdict: String?
    /// How much of each there is, 0–5, in the order Common Sense lists them.
    public var contentAreas: [ContentAreaLevel]

    public init(
        url: String,
        title: String,
        year: Int?,
        mediaType: String?,
        ageRecommendation: Int?,
        officialRating: String?,
        overallRating: Int?,
        parentsSay: Int?,
        kidsSay: Int?,
        verdict: String?,
        contentAreas: [ContentAreaLevel],
    ) {
        self.url = url
        self.title = title
        self.year = year
        self.mediaType = mediaType
        self.ageRecommendation = ageRecommendation
        self.officialRating = officialRating
        self.overallRating = overallRating
        self.parentsSay = parentsSay
        self.kidsSay = kidsSay
        self.verdict = verdict
        self.contentAreas = contentAreas
    }
}

/// What Common Sense rates a title's content on. The raw value is Kotlin's name, as saved.
public enum ContentArea: String, Codable, Hashable, Sendable, CaseIterable {
    case positiveMessages = "PositiveMessages"
    case positiveRoleModels = "PositiveRoleModels"
    case diverseRepresentations = "DiverseRepresentations"
    case violence = "Violence"
    case sex = "Sex"
    case language = "Language"
    case consumerism = "Consumerism"
    case drinkingDrugsSmoking = "DrinkingDrugsSmoking"
}

/// How much of one content area a title has, 0–5.
public struct ContentAreaLevel: Codable, Hashable, Sendable {
    public var area: ContentArea
    public var level: Int

    public init(area: ContentArea, level: Int) {
        self.area = area
        self.level = level
    }
}
