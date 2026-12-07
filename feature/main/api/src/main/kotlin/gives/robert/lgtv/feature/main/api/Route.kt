package gives.robert.lgtv.feature.main.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/** The tabs in Main's top bar, left to right. Search is last, at the far end. */
enum class MainTab { Home, Movies, Shows, Search }

/**
 * The signed-in part of the app: one top bar (tabs, settings) over its own back stack of screens,
 * opening on [tab]. Opened from server select (picking a user) with `push(Main())`, so Back returns there;
 * `push(Main(MainTab.Movies))` opens straight on Movies.
 */
@Serializable
data class Main(val tab: MainTab = MainTab.Home) : NavKey
