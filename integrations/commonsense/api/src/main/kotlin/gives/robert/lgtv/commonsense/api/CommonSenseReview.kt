package gives.robert.lgtv.commonsense.api

/**
 * Common Sense Media's review of a movie or show. [url] is its page and identifies it. Ratings
 * are 0–5 (null when the page has none); [ageRecommendation] is the age it suits from ("6" = 6+).
 */
data class CommonSenseReview(
    val url: String,
    val title: String,
    val year: Int?,
    val mediaType: String?,
    val ageRecommendation: Int?,
    /** The MPAA or TV rating ("PG", "TV-Y"). */
    val officialRating: String?,
    val overallRating: Int?,
    val parentsSay: Int?,
    val kidsSay: Int?,
    /** The one-line verdict ("Growing up is emotional in thoughtful sequel; some peril."). */
    val verdict: String?,
    /** How much of each there is, 0–5, in the order Common Sense lists them. */
    val contentAreas: Map<ContentArea, Int>,
)

/** What Common Sense rates a title's content on. */
enum class ContentArea {
    PositiveMessages,
    PositiveRoleModels,
    DiverseRepresentations,
    Violence,
    Sex,
    Language,
    Consumerism,
    DrinkingDrugsSmoking,
}

/**
 * Looking titles up on Common Sense Media. A lookup runs elsewhere (on Apify) and takes a while,
 * so it's started, checked now and then (each check has the reviews found so far), and stopped.
 * Every call throws when the service can't be reached or says no.
 */
interface CommonSenseApi {
    /** Starts looking up [titles] (any number) by Common Sense's search. */
    suspend fun start(titles: List<String>): CommonSenseLookup

    /**
     * Starts reading the review [pages] (Common Sense URLs) as they are: for titles the search
     * misses. A URL that isn't a review page gives nothing.
     */
    suspend fun startPages(pages: List<String>): CommonSenseLookup

    /** What [lookup] has found so far, and whether it's still going. */
    suspend fun check(lookup: CommonSenseLookup): LookupProgress

    /** Stops [lookup] (it can carry on after it has everything). */
    suspend fun stop(lookup: CommonSenseLookup)
}

/** A started lookup: [id] is the run, [resultsId] where its reviews go. Kept between checks. */
data class CommonSenseLookup(val id: String, val resultsId: String)

/** The reviews found so far ([matches]), and where the lookup is. */
data class LookupProgress(val matches: List<CommonSenseMatch>, val state: LookupState)

enum class LookupState {
    Running,

    /** Done: every title it could find is in. */
    Finished,

    /** Ended before it finished (failed, timed out, stopped by someone else): what's in is all there is. */
    EndedEarly,
}

/** A review, and the [query] (one of the titles asked for) it was found for. */
data class CommonSenseMatch(val query: String, val review: CommonSenseReview)
