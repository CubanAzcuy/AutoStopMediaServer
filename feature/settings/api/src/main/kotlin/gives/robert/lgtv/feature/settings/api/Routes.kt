package gives.robert.lgtv.feature.settings.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/** The settings menu, opened from the gear. */
@Serializable
data object Settings : NavKey

/** Credits for art and the open-source libraries the app uses, with their licenses. */
@Serializable
data object Attributions : NavKey
