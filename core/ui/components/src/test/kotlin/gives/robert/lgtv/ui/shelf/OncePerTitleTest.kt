package gives.robert.lgtv.ui.shelf

import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import org.junit.Assert.assertEquals
import org.junit.Test

class OncePerTitleTest {

    @Test
    fun aRepeatedIdIsShownOnceInItsFirstPlace() {
        val cards = listOf("1", "2", "1", "3").map { id -> InteractiveMediaItem(movie(id), onclick = {}) }

        assertEquals(listOf("1", "2", "3"), cards.oncePerTitle().map { card -> card.mediaItem.id })
    }

    @Test
    fun gridTilesTooAreShownOnce() {
        val tiles = listOf("1", "1", "2").map { id -> posterTileOf(movie(id), available = true) {} }

        assertEquals(listOf("1", "2"), tiles.oncePerTile().map { tile -> tile.mediaItem.id })
    }

    private fun movie(id: String) =
        MediaItem(id = id, name = "Movie $id", year = null, type = ItemType.MOVIE, libraryId = null, sortName = "Movie $id")
}
