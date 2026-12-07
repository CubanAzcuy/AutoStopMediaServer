package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import kotlin.math.roundToInt
import kotlin.random.Random

/**
 * The poster grid's [SIZE] titles. Only movies and episodes that can play now ([fits]: in the
 * time left, for a timed account) and whose length is known.
 * - Where from: [FAVORITE_SHARE] of them favourites; of the rest, [REWATCHED_SHARE] watched more
 *   than once; the rest at random. A source that runs short leaves its places to random.
 * - What: about half movies, half TV; movies stop at half, TV fills whatever's left.
 * - Each pick is the longest that fits (the most out of the time), from its source.
 * - Not enough of anything: whatever fits fills the rest.
 * Coming back from playing: the titles in [keep] stay, and only the gaps (what was watched, what
 * no longer fits) get new ones; nothing in [exclude] comes back. The result is one list, shortest
 * first.
 */
internal object HomeGrid {
    const val SIZE = 25
    private const val FAVORITE_SHARE = 0.25
    private const val REWATCHED_SHARE = 0.30

    fun pick(
        favorites: List<MediaItem>,
        rewatched: List<MediaItem>,
        randomMovies: List<MediaItem>,
        randomEpisodes: List<MediaItem>,
        fits: (MediaItem) -> Boolean,
        keep: List<MediaItem> = emptyList(),
        exclude: Set<String> = emptySet(),
        random: Random = Random.Default,
    ): List<MediaItem> {
        val picked = LinkedHashMap<String, MediaItem>()
        keep.take(SIZE).forEach { item -> picked[item.id] = item }
        val movieCap = SIZE / 2
        fun movies() = picked.values.count { it.type == ItemType.MOVIE }
        fun usable(item: MediaItem) =
            item.id !in picked && item.id !in exclude && item.runtime != null &&
                (item.type == ItemType.MOVIE || item.type == ItemType.EPISODE) && fits(item)

        /** Up to [count] from [pool]: the kind that's behind first, the longest of it. */
        fun takeFrom(pool: List<MediaItem>, count: Int, capMovies: Boolean = true) {
            repeat(count.coerceAtLeast(0)) {
                if (picked.size >= SIZE) return
                val moviesAllowed = !capMovies || movies() < movieCap
                val wantMovie = moviesAllowed && movies() <= picked.size - movies()
                val candidates = pool.filter(::usable)
                val next = candidates.filter { (it.type == ItemType.MOVIE) == wantMovie }.maxByOrNull { it.runtime!! }
                    ?: candidates.filter { it.type == ItemType.EPISODE || moviesAllowed }.maxByOrNull { it.runtime!! }
                    ?: return
                picked[next.id] = next
            }
        }

        val favoriteCount = (SIZE * FAVORITE_SHARE).roundToInt()
        val rewatchedCount = ((SIZE - favoriteCount) * REWATCHED_SHARE).roundToInt()
        val favoriteIds = favorites.map { it.id }.toSet()
        val rewatchedIds = rewatched.map { it.id }.toSet()
        val randomPool = (randomMovies + randomEpisodes).shuffled(random)
        // What's kept counts towards its source's share.
        takeFrom(favorites, favoriteCount - picked.keys.count { it in favoriteIds })
        takeFrom(rewatched, rewatchedCount - picked.keys.count { it in rewatchedIds && it !in favoriteIds })
        takeFrom(randomPool, SIZE - picked.size)
        // Short: anything that fits, movies past half too.
        takeFrom(randomPool + favorites + rewatched, SIZE - picked.size, capMovies = false)
        return picked.values.sortedBy { it.runtime }
    }
}
