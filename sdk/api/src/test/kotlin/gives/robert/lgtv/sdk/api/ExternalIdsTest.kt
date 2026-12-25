package gives.robert.lgtv.sdk.api

import gives.robert.lgtv.sdk.api.library.ExternalIds
import org.junit.Assert.assertEquals
import org.junit.Test

class ExternalIdsTest {

    @Test
    fun aBlankGuidIsNoId() {
        assertEquals(ExternalIds.None, ExternalIds.fromGuids(listOf("imdb://", "tmdb://", "tvdb:// ")))
    }

    @Test
    fun guidsAreReadByScheme() {
        assertEquals(ExternalIds(tmdb = 603, imdb = "tt0000603"), ExternalIds.fromGuids(listOf("imdb://tt0000603", "tmdb://603")))
    }
}
