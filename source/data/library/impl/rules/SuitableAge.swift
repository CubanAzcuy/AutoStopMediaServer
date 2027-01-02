import SdkApi

/// The age a title is suitable from: an age set by hand, else Common Sense's, else its rating's. In
/// Kotlin this is in integrations/commonsense/api; it is here until that module is ported.
func suitableAge(officialRating: String?, commonSenseAge: Int?, ownAge: Int? = nil) -> Int? {
    ownAge ?? commonSenseAge ?? officialRatingAge(officialRating)
}
