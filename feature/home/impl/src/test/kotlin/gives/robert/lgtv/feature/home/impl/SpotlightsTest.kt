package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.ShelfKey
import org.junit.Assert.assertEquals
import org.junit.Test
import kotlin.random.Random

class SpotlightsTest {

    private val resumed = movie("resumed")
    private val newest = listOf(movie("new1"), movie("new2"), movie("new3"), movie("new4"))
    private val favorite = movie("favorite")
    private val randomMovie = movie("random")

    @Test
    fun continueWatchingThenThreeNewestThenAFavourite() {
        val spotlights = spotlightsOf(
            shelves = mapOf(ShelfKey.CONTINUE_WATCHING to listOf(resumed), ShelfKey.LATEST to newest),
            favorites = listOf(favorite),
            randomMovies = listOf(randomMovie),
        )

        assertEquals(listOf("resumed", "new1", "new2", "new3", "favorite"), spotlights.map { item -> item.id })
    }

    @Test
    fun noFavouritesMeansARandomMovie() {
        val spotlights = spotlightsOf(
            shelves = mapOf(ShelfKey.LATEST to newest.take(1)),
            favorites = emptyList(),
            randomMovies = listOf(randomMovie),
        )

        assertEquals(listOf("new1", "random"), spotlights.map { item -> item.id })
    }

    @Test
    fun anItemIsNeverInTwice() {
        // What's being continued was also just added, and is the only favourite.
        val spotlights = spotlightsOf(
            shelves = mapOf(ShelfKey.CONTINUE_WATCHING to listOf(resumed), ShelfKey.LATEST to listOf(resumed) + newest),
            favorites = listOf(resumed),
            randomMovies = listOf(resumed, randomMovie),
            random = Random(0),
        )

        // Still three newest after skipping it, and the random movie that isn't already in.
        assertEquals(listOf("resumed", "new1", "new2", "new3", "random"), spotlights.map { item -> item.id })
    }

    @Test
    fun aNewUserGetsJustARandomMovie() {
        val spotlights = spotlightsOf(shelves = emptyMap(), favorites = emptyList(), randomMovies = listOf(randomMovie))

        assertEquals(listOf("random"), spotlights.map { item -> item.id })
    }

    private fun movie(id: String) = MediaItem(id, id, null, ItemType.MOVIE, libraryId = null)
}
