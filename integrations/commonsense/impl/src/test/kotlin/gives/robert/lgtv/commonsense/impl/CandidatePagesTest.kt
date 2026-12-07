package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.commonsense.api.commonSenseSlug
import gives.robert.lgtv.commonsense.api.isCommonSenseReviewUrl
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.testing.FakeLanguageModel
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CandidatePagesTest {
    private val arrietty = CatalogItem("a1", CatalogKind.MOVIE, "Arrietty", "Arrietty", 2010, null, emptyList(), null, null)

    @Test
    fun slugsLikeCommonSense() {
        assertEquals("godzilla-king-of-the-monsters", commonSenseSlug("Godzilla: King of the Monsters"))
        assertEquals("aeon-flux", commonSenseSlug("Æon Flux"))
        assertEquals("how-to-lose-friends-and-alienate-people", commonSenseSlug("How to Lose Friends & Alienate People"))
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
