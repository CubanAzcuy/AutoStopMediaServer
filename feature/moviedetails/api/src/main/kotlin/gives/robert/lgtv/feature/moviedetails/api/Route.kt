package gives.robert.lgtv.feature.moviedetails.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/** A movie's details page: [itemId] is the server's id for it (MediaItem.id). Opens inside Main. */
@Serializable
data class MovieDetails(val itemId: String) : NavKey

/**
 * A title's overview for an age-limited sub account: only the top of the page (title, age,
 * description, play), nothing to wander off into. Episodes open it too. Opens inside Main.
 */
@Serializable
data class TitleOverview(val itemId: String) : NavKey
