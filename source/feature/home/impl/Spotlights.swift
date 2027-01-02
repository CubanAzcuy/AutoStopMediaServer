import SdkApi

/// How many of the newest items the spotlight shows.
private let newestInSpotlight = 3

/// Home's spotlight cards, each item once, in this order:
/// 1. the first item in Continue watching;
/// 2. the `newestInSpotlight` newest added (skipping one already in);
/// 3. one of the user's `favorites` at random; if they have none (or all are in already), one of
///    `randomMovies`.
/// Any of them can be missing (a new user has nothing to continue).
func spotlightsOf(
    shelves: Shelves,
    favorites: [MediaItem],
    randomMovies: [MediaItem],
    random: inout some RandomNumberGenerator,
) -> [MediaItem] {
    var picked: [MediaItem] = []
    var ids = Set<String>()
    if let resumed = shelves[.continueWatching]?.first, ids.insert(resumed.id).inserted {
        picked.append(resumed)
    }
    for newest in (shelves[.latest] ?? []).filter({ !ids.contains($0.id) })
        .prefix(newestInSpotlight) where ids.insert(newest.id).inserted
    {
        picked.append(newest)
    }
    let extra =
        favorites.shuffled(using: &random).first { !ids.contains($0.id) }
        ?? randomMovies.shuffled(using: &random).first { !ids.contains($0.id) }
    if let extra { picked.append(extra) }
    return picked
}
