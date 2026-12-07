package gives.robert.lgtv.sdk.api.user

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.Session

/** The signed-in user and the other profiles on the server. Bound to a session (no Session parameters). */
interface UserApi {
    /** Who's signed in, fresh from the server (name or avatar may have changed). */
    suspend fun currentUser(): ApiResult<UserProfile>

    /** The profiles on the server (Jellyfin users, Plex Home users), with names and avatars. */
    suspend fun listUsers(): ApiResult<List<UserProfile>>

    /** Switches to [user]: the new [Session]. [pin] is their PIN or password when [UserProfile.requiresPin]. */
    suspend fun selectUser(user: UserProfile, pin: String?): ApiResult<Session>
}
