package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.commonsense.api.CommonSenseMatch
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MatchingTest {
    private fun item(title: String, year: Int?, kind: CatalogKind = CatalogKind.MOVIE) =
        CatalogItem(itemId = title, kind = kind, title = title, sortName = title, year = year, overview = null, genres = emptyList(), officialRating = null, posterUrl = null)

    private fun match(query: String, year: Int?, mediaType: String? = "movie") = CommonSenseMatch(
        query = query,
        review = CommonSenseReview(
            url = "https://example.org/$query", title = query, year = year, mediaType = mediaType, ageRecommendation = 10,
            officialRating = null, overallRating = null, parentsSay = null, kidsSay = null, verdict = null, contentAreas = emptyMap(),
        ),
    )

    @Test
    fun sameTitleAndYearMatches() = assertTrue(match("Con Air", 1997).isFor(item("con air", 1997)))

    @Test
    fun aYearApartStillMatches() = assertTrue(match("Dune", 2022).isFor(item("Dune", 2021)))

    @Test
    fun aRemakeDoesNotMatch() = assertFalse(match("Ghost in the Shell", 2017).isFor(item("Ghost in the Shell", 1995)))

    @Test
    fun aShowDoesNotMatchAMovieReview() = assertFalse(match("Bluey", 2019, mediaType = "movie").isFor(item("Bluey", 2019, CatalogKind.SHOW)))

    @Test
    fun aShowMatchesWhateverItsYear() = assertTrue(match("Dragon Ball", 1995, mediaType = "tv").isFor(item("Dragon Ball", 1986, CatalogKind.SHOW)))

    @Test
    fun aMovieTwoYearsApartMatches() = assertTrue(match("Princess Mononoke", 1999).isFor(item("Princess Mononoke", 1997)))

    @Test
    fun aTvMovieMatchesOnlyItsOwnYear() {
        assertTrue(match("Mr. Monk's Last Case", 2023, mediaType = "tv").isFor(item("Mr. Monk's Last Case", 2023)))
        assertFalse(match("Bluey", 2019, mediaType = "tv").isFor(item("Bluey", 2018)))
    }

    @Test
    fun anotherTitleDoesNotMatch() = assertFalse(match("Bluey", 2019).isFor(item("Bluey's Big Play", 2019)))
}
