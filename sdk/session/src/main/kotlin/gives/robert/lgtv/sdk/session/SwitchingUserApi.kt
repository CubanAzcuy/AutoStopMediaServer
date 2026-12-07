package gives.robert.lgtv.sdk.session

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.onContent
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.api.user.UserProfile

/**
 * The session's [UserApi]: the server's, plus starting the new user's session when [selectUser]
 * works, as that user (a fresh graph replaces this one). Everything else goes straight to [server].
 */
internal class SwitchingUserApi(
    private val server: UserApi,
    private val active: AccountSession,
    private val signInManager: SignInManager,
) : UserApi by server {

    override suspend fun selectUser(user: UserProfile, pin: String?): ApiResult<Session> =
        server.selectUser(user, pin).onContent { session -> signInManager.signIn(PrimaryAccountOwner(active.kind, active.serverName, session)) }
}
