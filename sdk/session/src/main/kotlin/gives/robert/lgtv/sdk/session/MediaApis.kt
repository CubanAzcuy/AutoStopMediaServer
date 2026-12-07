package gives.robert.lgtv.sdk.session

import android.app.Application
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.RatingCeiling
import gives.robert.lgtv.sdk.api.server.ServerApi
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.jellyfin.JellyfinClient
import gives.robert.lgtv.sdk.jellyfin.JellyfinLibraryApi
import gives.robert.lgtv.sdk.jellyfin.JellyfinServerApi
import gives.robert.lgtv.sdk.jellyfin.JellyfinUserApi
import gives.robert.lgtv.sdk.plex.PlexClient
import gives.robert.lgtv.sdk.plex.PlexLibraryApi
import gives.robert.lgtv.sdk.plex.PlexServerApi
import gives.robert.lgtv.sdk.plex.PlexUserApi
import gives.robert.lgtv.sdk.plex.http.createPlex
import io.ktor.client.HttpClient

/**
 * The APIs for a kind of server (Jellyfin or Plex), split by purpose:
 * - [server]: reaching a server and signing in. No session.
 * - [users] / [library]: bound to a session, read from [SessionProvider] on every call. A 401 from
 *   any of their calls runs `onUnauthorized` (the session graph ends the session there).
 *
 * Screens before sign-in use [server]; signed-in screens inject UserApi / LibraryApi from the
 * session graph, which builds them here. Injected so tests can hand back fakes.
 */
interface MediaApis {
    fun server(kind: ServerKind): ServerApi

    fun users(kind: ServerKind, session: SessionProvider, onUnauthorized: suspend () -> Unit): UserApi

    /** [ceiling]: ask the server only for titles rated up to it (a sub account's age limit); null: everything. */
    fun library(kind: ServerKind, session: SessionProvider, onUnauthorized: suspend () -> Unit, ceiling: RatingCeiling? = null): LibraryApi
}

@ContributesBinding(AppScope::class)
@SingleIn(AppScope::class)
@Inject
class DefaultMediaApis(
    private val application: Application,
    /** The app's JSON API client (core/network): Plex's calls go through it. */
    private val http: HttpClient,
    /** This TV's own id and name, so two TVs don't sign each other out. */
    private val device: DeviceIdentity,
) : MediaApis {

    // One client per server type for the whole app, made on first use.
    private val jellyfin by lazy { JellyfinClient(application, deviceId = device.id, deviceName = device.name) }
    private val plex by lazy {
        PlexClient(
            createPlex {
                httpClient = http
                clientInfo = clientInfo.copy(clientId = device.id, device = device.name)
            },
        )
    }

    override fun server(kind: ServerKind): ServerApi = when (kind) {
        ServerKind.JELLYFIN -> JellyfinServerApi(jellyfin)
        ServerKind.PLEX -> PlexServerApi(plex)
    }

    override fun users(kind: ServerKind, session: SessionProvider, onUnauthorized: suspend () -> Unit): UserApi = when (kind) {
        ServerKind.JELLYFIN -> JellyfinUserApi(jellyfin, session, onUnauthorized)
        ServerKind.PLEX -> PlexUserApi(plex, session, onUnauthorized)
    }

    override fun library(kind: ServerKind, session: SessionProvider, onUnauthorized: suspend () -> Unit, ceiling: RatingCeiling?): LibraryApi = when (kind) {
        ServerKind.JELLYFIN -> JellyfinLibraryApi(jellyfin, session, onUnauthorized, ceiling)
        ServerKind.PLEX -> PlexLibraryApi(plex, session, onUnauthorized, ceiling)
    }
}
