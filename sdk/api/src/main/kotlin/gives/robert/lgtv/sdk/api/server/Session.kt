package gives.robert.lgtv.sdk.api.server

import gives.robert.lgtv.sdk.api.user.UserProfile

/**
 * A signed-in connection to a server. [user] is who it's signed in as, or null if the server
 * didn't say. A Plex account sign-in before a server is picked has plex.tv as [baseUrl].
 */
data class Session(val baseUrl: String, val accessToken: String, val user: UserProfile?) {
    val userId: String? get() = user?.id
}

/**
 * Where the session-bound APIs (UserApi, LibraryApi) get their session: read on every call, so
 * they always use the current one.
 */
typealias SessionProvider = () -> Session
