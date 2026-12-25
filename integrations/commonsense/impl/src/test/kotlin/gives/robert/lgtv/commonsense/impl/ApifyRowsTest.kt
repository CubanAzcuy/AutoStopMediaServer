package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.network.ApiJson
import kotlinx.serialization.json.JsonArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ApifyRowsTest {

    @Test
    fun oneOddRowDoesNotLoseTheRest() {
        val rows = ApiJson.parseToJsonElement(
            """
            [
              {"title": "The Blue Kettle", "release_year": "2001", "age_recommendation": 8, "parents_say_rating": 4.5, "kids_say_rating": "N/A"},
              {"title": "", "release_year": 1999},
              {"release_year": 1999},
              "not a row",
              {"title": {"odd": true}},
              {"title": "Paper Harbour", "release_year": null, "csm_overall_rating": {"odd": true}}
            ]
            """,
        ) as JsonArray

        val results = readItems(rows)

        assertEquals(listOf("The Blue Kettle", "Paper Harbour"), results.items.map { item -> item.title })
        assertEquals(4, results.skipped)
        val kettle = results.items.first()
        assertEquals(2001, kettle.releaseYear)
        assertEquals(8, kettle.ageRecommendation)
        assertEquals(5, kettle.parentsSay)
        assertNull(kettle.kidsSay)
        assertNull(results.items.last().releaseYear)
        assertNull(results.items.last().overallRating)
    }
}
