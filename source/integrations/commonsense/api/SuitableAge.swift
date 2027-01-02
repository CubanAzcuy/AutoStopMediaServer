import SdkApi

/// The youngest age a title suits, by the first that says: your own age for it (`ownAge`, set when
/// you disagree), then Common Sense's (`commonSenseAge`), then the age its MPAA or TV rating
/// (`officialRating`) stands for. Nil when none says (an unrated title: age-limited sub accounts
/// hide it).
public func suitableAge(officialRating: String?, commonSenseAge: Int?, ownAge: Int? = nil) -> Int? {
    ownAge ?? commonSenseAge ?? officialRatingAge(officialRating)
}
