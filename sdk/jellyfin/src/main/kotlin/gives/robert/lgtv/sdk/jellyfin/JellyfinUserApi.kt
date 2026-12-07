package gives.robert.lgtv.sdk.jellyfin

import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.onUnauthorized
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.api.user.UserProfile
import org.jellyfin.sdk.api.client.extensions.authenticateUserByName
import org.jellyfin.sdk.api.client.extensions.authenticationApi
import org.jellyfin.sdk.api.client.extensions.userApi

/** Jellyfin users, as [sessionProvider]'s user. */
class JellyfinUserApi(
    private val client: JellyfinClient,
    private val sessionProvider: SessionProvider,
    /** Called when the server rejects this session's token (401): the session graph ends it. */
    private val onUnauthorized: suspend () -> Unit,
) : UserApi {

    /** [block] as the signed-in session, on the IO threads, failures as errors; a 401 calls [onUnauthorized]. */
    private suspend inline fun <T> run(crossinline block: suspend JellyfinClient.(Session) -> T): ApiResult<T> =
        client.run(sessionProvider, block).onUnauthorized(onUnauthorized)

    override suspend fun currentUser(): ApiResult<UserProfile> = run { session -> apiForSession(session).userApi.getCurrentUser().content.toUserProfile(session.baseUrl) }

    override suspend fun listUsers(): ApiResult<List<UserProfile>> = run { session -> apiForSession(session).userApi.getUsers().content.map { it.toUserProfile(session.baseUrl) } }

    override suspend fun selectUser(user: UserProfile, pin: String?): ApiResult<Session> = run { session ->
        // Jellyfin profiles are switched by signing in as that user with the password.
        val result = apiForSession(session.baseUrl).authenticationApi.authenticateUserByName(user.name, pin.orEmpty()).content
        val token = result.accessToken ?: throw ApiException(ApiError.SignInRejected(user.name))
        Session(baseUrl = session.baseUrl, accessToken = token, user = result.user?.toUserProfile(session.baseUrl) ?: user)
    }
}
