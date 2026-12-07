package gives.robert.lgtv.sdk.plex

import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.onUnauthorized
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.api.user.UserProfile
import gives.robert.lgtv.sdk.plex.http.PLEX_TV_BASE

/** Plex account and Home users, as [sessionProvider]'s user. */
class PlexUserApi(
    private val client: PlexClient,
    private val sessionProvider: SessionProvider,
    /** Called when the server rejects this session's token (401): the session graph ends it. */
    private val onUnauthorized: suspend () -> Unit,
) : UserApi {

    // After a Home switch the token is that Home user's, so this is them.
    /** [block] as the signed-in session; [address] where the call goes (plex.tv here), failures as errors (see PlexClient.run). */
    private suspend inline fun <T> run(
        address: String? = null,
        crossinline block: suspend PlexClient.(Session) -> T,
    ): ApiResult<T> = client.run(sessionProvider, address, block).onUnauthorized(onUnauthorized)

    override suspend fun currentUser(): ApiResult<UserProfile> = run(PLEX_TV_BASE) { session ->
        plex.createApi(accessToken = session.accessToken).userApi.getAccount().content.toUserProfile()
    }

    override suspend fun listUsers(): ApiResult<List<UserProfile>> = run(PLEX_TV_BASE) { session ->
        plex.createApi(accessToken = session.accessToken).userApi.getHomeUsers().content.map {
            UserProfile(id = it.id.toString(), name = it.title ?: it.username ?: "", requiresPin = it.isProtected, imageUrl = it.thumb)
        }
    }

    override suspend fun selectUser(user: UserProfile, pin: String?): ApiResult<Session> = run(PLEX_TV_BASE) { session ->
        val token = plex.createApi(accessToken = session.accessToken).userApi
            .switchHomeUser(userId = user.id.toLong(), pin = pin).content.authToken
            ?.takeIf { it.isNotBlank() }
            ?: throw ApiException(ApiError.SignInRejected(user.name))
        Session(baseUrl = session.baseUrl, accessToken = token, user = user)
    }
}
