package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.commonsense.api.commonSenseSlug
import gives.robert.lgtv.commonsense.api.isCommonSenseReviewUrl
import gives.robert.lgtv.commonsense.api.normalizedReviewUrl
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.testing.FakeLanguageModel
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CandidatePagesTest {
    private val arrietty = CatalogItem("a1", CatalogKind.MOVIE, "Arrietty", "Arrietty", 2010, null, emptyList(), null, null)

    @Test
    fun slugsLikeCommonSense() {
        assertEquals("godzilla-king-of-the-monsters", commonSenseSlug("Godzilla: King of the Monsters"))
        assertEquals("aeon-flux", commonSenseSlug("Æon Flux"))
        assertEquals("how-to-lose-friends-and-alienate-people", commonSenseSlug("How to Lose Friends & Alienate People"))
        assertEquals("amelie", commonSenseSlug("Amélie"))
        assertEquals("oceans-eleven", commonSenseSlug("Ocean's Eleven"))
        assertEquals("schindlers-list", commonSenseSlug("Schindler’s List"))
        assertEquals("wall-e", commonSenseSlug("WALL·E"))
    }

    @Test
    fun anAddressAsTypedIsNormalised() {
        val page = "https://www.commonsensemedia.org/movie-reviews/heat"
        listOf(
            "commonsensemedia.org/movie-reviews/heat",
            "www.commonsensemedia.org/movie-reviews/heat/",
            " Https://CommonSenseMedia.org/movie-reviews/heat?utm=1#top ",
            "http://www.commonsensemedia.org/movie-reviews/heat",
        ).forEach { typed -> assertEquals(typed, page, normalizedReviewUrl(typed)) }
        assertNull(normalizedReviewUrl("example.org/movie-reviews/heat"))
        assertNull(normalizedReviewUrl("https://commonsensemedia.org.example.org/movie-reviews/heat"))
        assertNull(normalizedReviewUrl("ftp://commonsensemedia.org/movie-reviews/heat"))
        assertNull(normalizedReviewUrl("not a review"))
    }

    @Test
    fun theModelsSuggestionsComeFirstThenTheGuesses() = runTest {
        val model = FakeLanguageModel(reply = "Sure:\nhttps://www.commonsensemedia.org/movie-reviews/the-secret-world-of-arrietty\nthat's it")
        val pages = CandidatePages(model).forItem(arrietty)
        assertEquals(
            listOf(
                "https://www.commonsensemedia.org/movie-reviews/the-secret-world-of-arrietty",
                "https://www.commonsensemedia.org/movie-reviews/arrietty",
                "https://www.commonsensemedia.org/movie-reviews/arrietty-0",
                "https://www.commonsensemedia.org/movie-reviews/arrietty-1",
            ),
            pages,
        )
    }

    @Test
    fun knowsAReviewAddress() {
        assertTrue(isCommonSenseReviewUrl("https://www.commonsensemedia.org/tv-reviews/bluey"))
        assertFalse(isCommonSenseReviewUrl("https://www.commonsensemedia.org/search/bluey"))
        assertFalse(isCommonSenseReviewUrl("https://example.org/movie-reviews/bluey"))
    }
}
