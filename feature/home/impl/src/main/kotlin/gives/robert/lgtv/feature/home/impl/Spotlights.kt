package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.sdk.api.library.Shelves
import kotlin.random.Random

/** How many of the newest items the spotlight shows. */
private const val NEWEST_IN_SPOTLIGHT = 3

/**
 * Home's spotlight cards, each item once, in this order:
 * 1. the first item in Continue watching;
 * 2. the [NEWEST_IN_SPOTLIGHT] newest added (skipping one already in);
 * 3. one of the user's [favorites] at random; if they have none (or all are in already), one of
 *    [randomMovies].
 * Any of them can be missing (a new user has nothing to continue).
 */
internal fun spotlightsOf(
    shelves: Shelves,
    favorites: List<MediaItem>,
    randomMovies: List<MediaItem>,
    random: Random = Random.Default,
): List<MediaItem> {
    val picked = LinkedHashMap<String, MediaItem>()
    fun isNew(item: MediaItem) = item.id !in picked
    fun add(item: MediaItem?) {
        if (item != null && isNew(item)) picked[item.id] = item
    }

    add(shelves[ShelfKey.CONTINUE_WATCHING]?.firstOrNull())
    shelves[ShelfKey.LATEST].orEmpty().filter(::isNew).take(NEWEST_IN_SPOTLIGHT).forEach(::add)
    val favorite = favorites.shuffled(random).firstOrNull(::isNew)
    add(favorite ?: randomMovies.shuffled(random).firstOrNull(::isNew))
    return picked.values.toList()
}
