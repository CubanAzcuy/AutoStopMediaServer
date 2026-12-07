package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.network.ApiJson
import kotlinx.serialization.builtins.ListSerializer
import org.junit.Assert.assertEquals
import org.junit.Test

class CommonSenseItemTest {
    /** A record as the actor sends it (Zootopia): content_domains is a string holding JSON. */
    private val actorOutput = """
[
  {
    "title": "Zootopia",
    "release_year": 2016,
    "media_type": "movie",
    "age_recommendation": 8,
    "mpaa_esrb_rating": "PG",
    "csm_overall_rating": 4,
    "parents_say_rating": 4,
    "kids_say_rating": 4,
    "one_line_verdict": "Charming buddy-animal story promotes teamwork, perseverance.",
    "csm_url": "https://www.commonsensemedia.org/movie-reviews/zootopia",
    "matched_query": "Zootopia",
    "content_domains": "{\"positive_messages\":4,\"positive_role_models\":4,\"violence\":3,\"sex\":1,\"language\":2,\"consumerism\":1,\"drinking_drugs_smoking\":0,\"diverse_representations\":2}"
  }
]
"""

    @Test
    fun readsTheContentLevelsFromTheirString() {
        val item = ApiJson.decodeFromString(ListSerializer(CommonSenseItem.serializer()), actorOutput).single()
        assertEquals("Zootopia", item.title)
        assertEquals(8, item.ageRecommendation)
        assertEquals(3, item.contentDomains["violence"])
        assertEquals(8, item.contentDomains.size)
    }

    @Test
    fun readsAnObjectToo() {
        val item = ApiJson.decodeFromString(CommonSenseItem.serializer(), """{"title": "Bluey", "content_domains": {"violence": 1, "language": "n/a"}}""")
        assertEquals(mapOf("violence" to 1), item.contentDomains)
    }
}
