package gives.robert.lgtv.testing

import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.api.user.UserProfile

/** The one [UserApi] for tests: set the answers a test needs; any call left unset fails the test. */
class FakeUserApi(
    private val currentUser: ApiResult<UserProfile>? = null,
    private val listUsers: ApiResult<List<UserProfile>>? = null,
    private val selectUser: ApiResult<Session>? = null,
) : UserApi {
    override suspend fun currentUser() = currentUser.orFail("currentUser")

    override suspend fun listUsers() = listUsers.orFail("listUsers")

    override suspend fun selectUser(user: UserProfile, pin: String?) = selectUser.orFail("selectUser")
}
