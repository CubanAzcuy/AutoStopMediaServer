package gives.robert.lgtv.feature.home.impl

import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random
import kotlin.time.Duration.Companion.minutes

class HomeGridTest {
    private fun movie(id: String, minutes: Int) = MediaItem(id, "Movie $id", 2020, ItemType.MOVIE, libraryId = null, runtime = minutes.minutes)
    private fun episode(id: String, minutes: Int) = MediaItem(id, "Episode $id", 2020, ItemType.EPISODE, libraryId = null, runtime = minutes.minutes)
    private val fitsAnHour: (MediaItem) -> Boolean = { item -> item.runtime!! <= 60.minutes }

    @Test
    fun halfMoviesHalfTvTheLongestThatFitAndFavouritesFirst() {
        val movies = (1..40).map { movie("m$it", 30 + it) }          // 31..70 min: only up to 60 fit
        val episodes = (1..40).map { episode("e$it", 10 + it % 20) } // 10..29 min
        val favorites = listOf(movie("fav", 45), episode("favE", 22))
        val grid = HomeGrid.pick(favorites, rewatched = emptyList(), movies, episodes, fitsAnHour, random = Random(1))
        assertEquals(25, grid.size)
        assertEquals(12, grid.count { it.type == ItemType.MOVIE })
        assertTrue(grid.all { it.runtime!! <= 60.minutes })
        assertTrue(grid.any { it.id == "fav" } && grid.any { it.id == "favE" })
        // The longest movies that fit (60, 59, …), not short ones.
        assertTrue(grid.filter { it.type == ItemType.MOVIE && it.id != "fav" }.all { it.runtime!! >= 49.minutes })
    }

    @Test
    fun tvFillsWhatMoviesCantAndNothingTooLongGetsIn() {
        val movies = listOf(movie("m1", 50), movie("m2", 95))
        val episodes = (1..30).map { episode("e$it", 22) }
        val grid = HomeGrid.pick(emptyList(), emptyList(), movies, episodes, fitsAnHour, random = Random(2))
        assertEquals(25, grid.size)
        assertEquals(listOf("m1"), grid.filter { it.type == ItemType.MOVIE }.map { it.id })
        assertFalse(grid.any { it.id == "m2" })
        // Shortest first: the movie (50 min) after every episode (22).
        assertEquals("m1", grid.last().id)
    }

    @Test
    fun comingBackKeepsWhatsLeftAndSwapsWhatWasWatched() {
        val movies = (1..20).map { movie("m$it", 30 + it) }
        val episodes = (1..40).map { episode("e$it", 22) }
        val first = HomeGrid.pick(emptyList(), emptyList(), movies, episodes, fitsAnHour, random = Random(3))
        val watched = first.first().id
        // Back with 30 minutes left: the watched one and the movies over 30 (+ grace) go; the rest stay.
        val fitsHalfAnHour: (MediaItem) -> Boolean = { item -> item.runtime!! <= 30.minutes }
        val keep = first.filter { it.id != watched && fitsHalfAnHour(it) }
        val again = HomeGrid.pick(emptyList(), emptyList(), movies, episodes, fitsHalfAnHour, keep = keep, exclude = setOf(watched), random = Random(4))
        assertEquals(25, again.size)
        assertFalse(again.any { it.id == watched })
        assertTrue(again.all(fitsHalfAnHour))
        assertTrue(again.map { it.id }.containsAll(keep.map { it.id }))
    }
}
