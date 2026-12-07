package gives.robert.lgtv.feature.commonsense.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/**
 * Common Sense for the owner's library: sync, the titles it couldn't find, and every title, any
 * of which can be linked (or re-linked) to a review by hand.
 */
@Serializable
data object CommonSenseLibrary : NavKey
