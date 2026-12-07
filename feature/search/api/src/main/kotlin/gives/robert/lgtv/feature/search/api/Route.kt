package gives.robert.lgtv.feature.search.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/** Navigation route for the Search screen. */
@Serializable
data object Search : NavKey

/**
 * The poster grid look's search, full screen: type a name, see what matches as posters (a show
 * as its episodes, not the show), OK plays.
 */
@Serializable
data object GridSearch : NavKey
