package gives.robert.lgtv.feature.serveradd.impl

import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerApi
import gives.robert.lgtv.sdk.api.server.ServerInfo
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SessionProvider
import gives.robert.lgtv.sdk.api.server.SignInChallenge
import gives.robert.lgtv.sdk.api.user.UserApi
import gives.robert.lgtv.sdk.api.user.UserProfile
import gives.robert.lgtv.sdk.api.library.RatingCeiling
import gives.robert.lgtv.sdk.session.MediaApis
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.asFlow
import kotlin.time.Duration

/**
 * Fake Jellyfin server API: [found] answer discovery, and the Quick Connect code is approved after
 * [approvedAfterPolls] checks. Signing in to a server answers with a session for that server.
 */
class FakeJellyfin(
    private val approvedAfterPolls: Int = 2,
    private val found: List<DiscoveredServer> = emptyList(),
    /** Set to make connect() fail with this. */
    private val connectError: ApiError? = null,
) : ServerApi {
    override val kind = ServerKind.JELLYFIN
    private var polls = 0

    override fun discover(window: Duration): Flow<ApiResult<DiscoveredServer>> =
        found.map { ApiResult.Content(it) }.asFlow()

    override suspend fun connect(address: String): ApiResult<ServerInfo> {
        connectError?.let { return ApiResult.Error(it) }
        return ApiResult.Content(ServerInfo("Fake", "1.0", address))
    }

    override suspend fun startSignIn(server: ServerInfo?) =
        ApiResult.Content(SignInChallenge(code = "ABC123", pollId = "poll-1", serverUrl = server?.baseUrl))

    override suspend fun checkSignIn(challenge: SignInChallenge): ApiResult<Session?> {
        polls++
        val signedIn = Session(challenge.serverUrl.orEmpty(), "token-1", User)
        return ApiResult.Content(if (polls < approvedAfterPolls) null else signedIn)
    }

    companion object {
        /** Who approves the code. */
        val User = UserProfile(id = "user-1", name = "Rob", requiresPin = false, imageUrl = "http://fake/avatar.png")
    }
}

/** [MediaApis] for ServerAdd's tests: only the server API is used before sign-in. */
class FakeApis(private val server: ServerApi) : MediaApis {
    override fun server(kind: ServerKind): ServerApi = server
    override fun users(kind: ServerKind, session: SessionProvider, onUnauthorized: suspend () -> Unit): UserApi = error("not used before sign-in")
    override fun library(kind: ServerKind, session: SessionProvider, onUnauthorized: suspend () -> Unit, ceiling: RatingCeiling?): LibraryApi = error("not used before sign-in")
}
