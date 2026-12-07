package gives.robert.lgtv.feature.gallery.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/** Index of the UI component test screens. */
@Serializable
data object ComponentGallery : NavKey

/** One component test screen. [id] is the demo's name, from the gallery's list. */
@Serializable
data class ComponentDemo(val id: String) : NavKey
