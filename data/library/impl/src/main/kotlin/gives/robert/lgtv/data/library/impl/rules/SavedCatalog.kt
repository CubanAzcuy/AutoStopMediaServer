package gives.robert.lgtv.data.library.impl.rules

import gives.robert.lgtv.storage.api.AgeFacts
import gives.robert.lgtv.storage.api.CatalogRating
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn

/**
 * What the rules read of the owner's saved library ([catalog], as [owner]), kept in memory for the
 * session: read on first use, then again whenever the store says it changed (a sync, an age set by
 * hand). Nothing is read for an account with no limits.
 */
internal class SavedCatalog(
    private val catalog: CatalogStore,
    private val owner: LibraryOwner,
    private val sessionScope: CoroutineScope,
    private val io: CoroutineDispatcher,
) {
    /** One read of the saved library. */
    private data class Saved(
        val ageFacts: Map<String, AgeFacts>,
        val runtimes: Map<String, Long>,
        val setByHand: List<CatalogRating>,
    )

    /** Null until the first read is in. */
    private val saved: StateFlow<Saved?> by lazy {
        catalog.observeRatings(owner)
            .map { ratings -> savedFrom(ratings) }
            .flowOn(io)
            .stateIn(sessionScope, SharingStarted.Lazily, null)
    }

    /** Each saved title's age facts, by item id. */
    suspend fun ageFacts(): Map<String, AgeFacts> = saved.filterNotNull().first().ageFacts

    /** Each saved title's length in milliseconds, by item id (those the server gave one). */
    suspend fun runtimes(): Map<String, Long> = saved.filterNotNull().first().runtimes

    /** The saved titles with an age set by hand. */
    suspend fun setByHand(): List<CatalogRating> = saved.filterNotNull().first().setByHand

    private fun savedFrom(ratings: List<CatalogRating>) = Saved(
        ageFacts = ratings.associate { rating ->
            rating.item.itemId to AgeFacts(rating.item.officialRating, rating.commonSenseAge, rating.ownAge)
        },
        runtimes = ratings.mapNotNull { rating -> rating.item.runtimeMs?.let { length -> rating.item.itemId to length } }.toMap(),
        setByHand = ratings.filter { rating -> rating.ownAge != null },
    )
}
