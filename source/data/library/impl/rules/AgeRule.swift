import CoreStorageApi
import SdkApi

/// Only titles suitable for `maxAge` and younger (nil: no age limit, everything is kept).
///
/// An age the owner set by hand (on the title, or for an episode on its show) alone decides: within
/// the limit it's shown, whatever its official rating; above the limit it's hidden. Without one, a
/// title rated above the server's rating ceiling (`RatingCeiling`, one rating step above the limit)
/// is left out, whatever Common Sense says; within the ceiling its age is Common Sense's, else its
/// MPAA / TV rating's (`suitableAge`); an episode takes what it lacks from its show. A title with
/// no age at all is left out.
///
/// Lists are limited to the ceiling by the server, so the titles allowed by hand above it
/// (`allowedAboveCeiling`) have to be asked for one by one.
///
/// The ages come from the owner's saved library (`saved`): ratings the server gave when the owner
/// last loaded Movies / Shows, and the Common Sense reviews linked to them.
struct AgeRule: TitleRule {
    let saved: SavedCatalog
    let maxAge: Int?

    var limits: Bool { maxAge != nil }

    func keep(_ titles: [MediaItem]) async throws -> [MediaItem] {
        guard let maxAge else { return titles }
        let facts = try await saved.ageFacts()
        return titles.filter { suitableFor($0, limit: maxAge, facts: facts) }
    }

    /// The saved movies and shows an age set by hand allows although they're rated above the
    /// server's ceiling (usually none): the server's lists don't have them.
    func allowedAboveCeiling() async throws -> [CatalogItem] {
        guard let maxAge, let ceiling = RatingCeiling.forAge(maxAge) else { return [] }
        return try await saved.setByHand()
            .filter { rating in
                guard let ownAge = rating.ownAge, ownAge <= maxAge,
                    let ratingAge = officialRatingAge(rating.item.officialRating)
                else {
                    return false
                }
                return ratingAge > ceiling.age
            }
            .map(\.item)
    }

    private func suitableFor(_ title: MediaItem, limit: Int, facts: [String: AgeFacts]) -> Bool {
        let own = facts[title.id]
        let show = title.seriesId.flatMap { facts[$0] }
        if let ownAge = own?.ownAge ?? show?.ownAge { return ownAge <= limit }
        let rating = title.officialRating ?? own?.officialRating ?? show?.officialRating
        if let ceiling = RatingCeiling.forAge(limit), let ratingAge = officialRatingAge(rating),
            ratingAge > ceiling.age
        {
            return false
        }
        let age = suitableAge(
            officialRating: rating,
            commonSenseAge: own?.commonSenseAge ?? show?.commonSenseAge,
        )
        return age.map { $0 <= limit } ?? false
    }
}
