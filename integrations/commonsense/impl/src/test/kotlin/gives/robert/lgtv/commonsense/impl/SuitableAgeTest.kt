package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.sdk.api.library.officialRatingAge
import gives.robert.lgtv.commonsense.api.suitableAge
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SuitableAgeTest {
    @Test
    fun commonSenseWinsOverTheRating() {
        assertEquals(8, suitableAge("PG-13", commonSenseAge = 8))
        assertEquals(12, suitableAge("PG", commonSenseAge = 12))
    }

    @Test
    fun yourOwnAgeWinsOverBoth() {
        assertEquals(15, suitableAge("PG", commonSenseAge = 8, ownAge = 15))
        assertEquals(6, suitableAge(null, commonSenseAge = null, ownAge = 6))
    }

    @Test
    fun eitherAloneIsEnough() {
        assertEquals(17, suitableAge("R", commonSenseAge = null))
        assertEquals(6, suitableAge(null, commonSenseAge = 6))
    }

    @Test
    fun unratedHasNoAge() {
        assertNull(suitableAge("NR", commonSenseAge = null))
        assertNull(suitableAge(null, commonSenseAge = null))
    }

    @Test
    fun readsTvRatingsAndPrefixes() {
        assertEquals(4, officialRatingAge("TV-Y"))
        assertEquals(5, officialRatingAge("G"))
        assertEquals(10, officialRatingAge("PG"))
        assertEquals(10, officialRatingAge("E10+"))
        assertEquals(7, officialRatingAge("tv-y7"))
        assertEquals(13, officialRatingAge("US-PG-13"))
    }
}
