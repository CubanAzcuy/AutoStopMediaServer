package gives.robert.lgtv.sdk.api

import gives.robert.lgtv.sdk.api.library.RatingCeiling
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RatingCeilingTest {
    @Test
    fun theServerIsAskedForOneRatingStepAboveTheAge() {
        assertEquals("TV-Y", RatingCeiling.forAge(2)?.highest)
        assertEquals("TV-G", RatingCeiling.forAge(4)?.highest)
        assertEquals("TV-Y7", RatingCeiling.forAge(5)?.highest)
        assertEquals("PG", RatingCeiling.forAge(7)?.highest)
        // 10: PG-13 too, since Common Sense can call one fine at 10.
        assertEquals("PG-13", RatingCeiling.forAge(10)?.highest)
        assertEquals("TV-14", RatingCeiling.forAge(13)?.highest)
        assertEquals("R", RatingCeiling.forAge(16)?.highest)
    }

    @Test
    fun seventeenAndOverAsksForEverything() {
        assertNull(RatingCeiling.forAge(17))
    }

    @Test
    fun plexIsToldWhatToLeaveOut() {
        assertEquals(listOf("TV-14", "R", "TV-MA", "NC-17"), RatingCeiling.forAge(10)?.excluded)
    }
}
