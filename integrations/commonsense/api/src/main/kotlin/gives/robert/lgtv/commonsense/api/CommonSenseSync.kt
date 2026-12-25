package gives.robert.lgtv.commonsense.api

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.flowOf

/**
 * Fetches Common Sense ratings for the signed-in user's library: every movie and show never
 * looked up, in one lookup that runs in the background. Each title is only ever looked up once
 * (found or not); [progress] follows along. One sync at a time.
 */
interface CommonSenseSync {
    val progress: StateFlow<SyncProgress>

    /** Starts a sync, unless one is running. */
    fun start()

    /**
     * The last resort, by hand: links [itemId] to the review at [pageUrl] (a Common Sense URL the
     * user found), read in the background. A page they chose is taken whatever its year.
     */
    fun linkPage(itemId: String, pageUrl: String)

    /** How reading the page last linked by hand for [itemId] is going, and every change to it. */
    fun pageLookup(itemId: String): Flow<PageLookup> = flowOf(PageLookup.None)
}

/** Where reading a page linked by hand is. */
sealed interface PageLookup {
    /** None linked (or it was replaced). */
    data object None : PageLookup

    data object Reading : PageLookup

    /** Read, and linked. */
    data object Read : PageLookup

    data class Failed(val reason: String) : PageLookup
}

/** Where a sync is. */
sealed interface SyncProgress {
    data object Idle : SyncProgress

    /** Going: [rated] of the [total] titles rated so far (0 total: still getting the library). */
    data class Running(val rated: Int, val total: Int) : SyncProgress

    /** Finished: [rated] newly rated of [total] looked up. */
    data class Done(val rated: Int, val total: Int) : SyncProgress

    data class Failed(val reason: String) : SyncProgress
}

/** Where a title stands on Common Sense. */
enum class RatingState {
    /** Not asked about yet (the next sync will). */
    NotLookedUp,

    /** Looked up; no review found (link one by hand). */
    NotFound,

    Rated,
}

/**
 * One of the library's titles and its Common Sense rating ([age] and [reviewUrl] when [state] is
 * Rated), its MPAA / TV rating, and the age set by hand when you disagree ([ownAge]: it wins).
 */
data class RatedTitle(
    val itemId: String,
    val title: String,
    val year: Int?,
    val isShow: Boolean,
    val state: RatingState,
    val age: Int?,
    val reviewUrl: String?,
    val officialRating: String? = null,
    val ownAge: Int? = null,
    /** What it files under A–Z ("Godfather, The"): the list is in this order. */
    val sortName: String = title,
)

/** The titles' Common Sense ratings, for the signed-in owner's library. */
interface CommonSenseRatings {
    /** [itemId]'s review (the server's item id); null while there's none. Updates when a sync finds one. */
    fun review(itemId: String): Flow<CommonSenseReview?>

    /** Every saved movie and show with its rating, A–Z; updates as syncs and links land. */
    fun library(): Flow<List<RatedTitle>>

    /** [itemId]'s age set by hand; null while there's none. Updates when it's set or cleared. */
    fun ownAge(itemId: String): Flow<Int?>

    /** Sets [itemId]'s age by hand (it wins over Common Sense and the rating); null goes back to them. */
    suspend fun setOwnAge(itemId: String, age: Int?)
}
