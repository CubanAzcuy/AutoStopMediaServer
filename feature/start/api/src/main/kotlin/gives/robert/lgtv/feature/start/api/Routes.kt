package gives.robert.lgtv.feature.start.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/** The first screen the app opens on: the boot animation, while the startup checks run. */
@Serializable
data object Start : NavKey

/** Where the app goes once the start screen is done. The app maps each to a screen. */
enum class StartDestination {
    /** No saved servers: add one. */
    AddServer,

    /** Saved servers, but not signed in to one: pick a server. */
    SelectServer,

    /** Signed in: straight to Home. */
    Home,
}
