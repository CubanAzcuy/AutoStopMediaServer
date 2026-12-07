package gives.robert.lgtv.feature.serverselect.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/**
 * Picking a saved server, then one of its saved users (which signs them in and opens Main).
 *
 * Deep link: with [baseUrl] (a saved server's address) it opens straight on that server's users.
 * ```
 * goTo(ServerSelect())                    // the server list
 * goTo(ServerSelect(baseUrl))             // that server's users
 * goTo(ServerSelect(baseUrl), Main())     // Main, with that server's users behind it
 * ```
 */
@Serializable
data class ServerSelect(val baseUrl: String? = null) : NavKey
