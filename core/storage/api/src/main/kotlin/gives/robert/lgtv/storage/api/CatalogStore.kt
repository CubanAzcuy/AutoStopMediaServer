package gives.robert.lgtv.storage.api

import gives.robert.lgtv.commonsense.api.CommonSenseReview
import kotlinx.coroutines.flow.Flow

/** Whose library: a user on a server. */
data class LibraryOwner(val baseUrl: String, val userId: String)

/** What says how old a viewer should be for a saved title: its MPAA / TV rating, its Common Sense age, and an age set by hand ([ownAge]). */
data class AgeFacts(val officialRating: String?, val commonSenseAge: Int?, val ownAge: Int? = null)

/** A movie or a show. */
enum class CatalogKind { MOVIE, SHOW }

/** A title in a user's library, as saved: enough to look it up and to show it. */
data class CatalogItem(
    /** The server's id. */
    val itemId: String,
    val kind: CatalogKind,
    val title: String,
    val sortName: String,
    val year: Int?,
    val overview: String?,
    val genres: List<String>,
    val officialRating: String?,
    val posterUrl: String?,
    /** Its length in milliseconds, when the server gave one. */
    val runtimeMs: Long? = null,
)

/**
 * Where a saved title stands on Common Sense: never [lookedUp]; looked up and not found (no
 * [reviewUrl]); or linked to the review at [reviewUrl], which says [commonSenseAge].
 */
data class CatalogRating(val item: CatalogItem, val lookedUp: Boolean, val reviewUrl: String?, val commonSenseAge: Int?, val ownAge: Int? = null)

/**
 * The users' libraries and the Common Sense reviews linked to their titles. A review is saved
 * once (by its page) and linked per server, so the same film on two servers shares it.
 */
interface CatalogStore {
    /** Replaces [owner]'s saved [kind] titles with [items]: titles no longer on the server go. */
    suspend fun saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: List<CatalogItem>)

    /** [owner]'s titles never looked up on Common Sense (found or not), A–Z. */
    suspend fun notLookedUp(owner: LibraryOwner): List<CatalogItem>

    /**
     * What a lookup on [baseUrl] found: [found] maps item ids to their reviews; [notFound] item
     * ids were looked up and had none (they aren't asked about again).
     */
    suspend fun saveCommonSense(baseUrl: String, found: Map<String, CommonSenseReview>, notFound: List<String>)

    /**
     * The backup lookup's candidates: review pages that might be each item's (item id → page URLs).
     * Replaces any saved for [baseUrl].
     */
    suspend fun saveCandidates(baseUrl: String, candidates: Map<String, List<String>>)

    /** The saved candidates for [baseUrl] (item id → page URLs). */
    suspend fun candidates(baseUrl: String): Map<String, List<String>>

    suspend fun clearCandidates(baseUrl: String)

    /** [owner]'s saved titles by item id (to check a page against the title it's for). */
    suspend fun items(owner: LibraryOwner, itemIds: Collection<String>): List<CatalogItem>

    /** [owner]'s saved titles' lengths in milliseconds, by item id (for timed sub accounts). */
    suspend fun runtimes(owner: LibraryOwner): Map<String, Long>

    /** [owner]'s saved titles' age facts, by item id (for the sub accounts' age limit). */
    suspend fun ageFacts(owner: LibraryOwner): Map<String, AgeFacts>

    /** Every one of [owner]'s saved titles with where it stands on Common Sense, A–Z; updates as it changes. */
    fun observeRatings(owner: LibraryOwner): Flow<List<CatalogRating>>

    /** Sets [itemId]'s age by hand on [baseUrl] (it wins over Common Sense and the rating); null clears it. */
    suspend fun setOwnAge(baseUrl: String, itemId: String, age: Int?)

    /** [itemId]'s age set by hand on [baseUrl]; null while there's none. */
    fun observeOwnAge(baseUrl: String, itemId: String): Flow<Int?>

    /** [itemId]'s review on [baseUrl]; null while it has none. Updates when one is saved. */
    fun observeCommonSense(baseUrl: String, itemId: String): Flow<CommonSenseReview?>
}
