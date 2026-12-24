package gives.robert.lgtv.feature.moviedetails.impl.details

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.rememberRetained
import kotlinx.coroutines.flow.combine

/** A title's age: Common Sense's [review] (once a sync has found one), and [ownAge], set by hand (it wins). */
data class AgeRating(val review: CommonSenseReview? = null, val ownAge: Int? = null)

/** [itemId]'s age, followed while the screen is shown (from the database: a sync or an edit changes it). */
@Composable
internal fun rememberAgeRating(ratings: CommonSenseRatings, itemId: String): AgeRating {
    var rating by rememberRetained(itemId) { mutableStateOf(AgeRating()) }
    StartedEffect(itemId) {
        combine(ratings.review(itemId), ratings.ownAge(itemId), ::AgeRating).collect { latest -> rating = latest }
    }
    return rating
}
