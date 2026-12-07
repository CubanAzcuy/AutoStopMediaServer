package gives.robert.lgtv.feature.serveradd.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/**
 * Adding a server, start to finish on one screen: pick Jellyfin or Plex, find it on the network
 * or type its address, then approve the sign-in code.
 *
 * Deep link: with [baseUrl] (a saved server's address) it adds a **user** to that server instead,
 * opening straight on its sign-in code. Back from there leaves the screen.
 * ```
 * push(ServerAdd())                    // a new server
 * push(ServerAdd(server.baseUrl))      // another user on a saved server
 * ```
 */
@Serializable
data class ServerAdd(val baseUrl: String? = null) : NavKey
