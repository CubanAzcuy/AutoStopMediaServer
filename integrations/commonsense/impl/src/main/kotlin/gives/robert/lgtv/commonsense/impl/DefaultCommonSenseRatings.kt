package gives.robert.lgtv.commonsense.impl

import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.RatedTitle
import gives.robert.lgtv.commonsense.api.RatingState
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/** [CommonSenseRatings] from the database, for the signed-in server (the library is the owner's). */
@ContributesBinding(SessionScope::class)
@Inject
class DefaultCommonSenseRatings(
    private val active: AccountSession,
    private val catalog: CatalogStore,
) : CommonSenseRatings {
    override fun review(itemId: String): Flow<CommonSenseReview?> = catalog.observeCommonSense(active.baseUrl, itemId)

    override fun ownAge(itemId: String): Flow<Int?> = catalog.observeOwnAge(active.baseUrl, itemId)

    /** Only the owner sets ages: a sub account's call does nothing. */
    override suspend fun setOwnAge(itemId: String, age: Int?) {
        if (active is PrimaryAccountOwner) catalog.setOwnAge(active.baseUrl, itemId, age)
    }

    override fun library(): Flow<List<RatedTitle>> =
        catalog.observeRatings(LibraryOwner(active.baseUrl, active.user?.id.orEmpty())).map { ratings ->
            ratings.map { rating ->
                RatedTitle(
                    itemId = rating.item.itemId,
                    title = rating.item.title,
                    year = rating.item.year,
                    isShow = rating.item.kind == CatalogKind.SHOW,
                    state = when {
                        rating.reviewUrl != null -> RatingState.Rated
                        rating.lookedUp -> RatingState.NotFound
                        else -> RatingState.NotLookedUp
                    },
                    age = rating.commonSenseAge,
                    reviewUrl = rating.reviewUrl,
                    officialRating = rating.item.officialRating,
                    ownAge = rating.ownAge,
                    sortName = rating.item.sortName,
                )
            }
        }
}
