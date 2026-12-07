package gives.robert.lgtv.sdk.jellyfin

import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.DiscoveredServer
import gives.robert.lgtv.sdk.api.server.ServerApi
import gives.robert.lgtv.sdk.api.server.ServerInfo
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SignInChallenge
import gives.robert.lgtv.sdk.api.server.normalizeServerAddress
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.channelFlow
import kotlinx.coroutines.withTimeoutOrNull
import org.jellyfin.sdk.api.client.extensions.authenticateWithQuickConnect
import org.jellyfin.sdk.api.client.extensions.authenticationApi
import org.jellyfin.sdk.api.client.extensions.systemApi
import kotlin.time.Duration

/** Finding a Jellyfin server and signing in with Quick Connect (matching the Plex PIN flow). Stateless. */
class JellyfinServerApi(private val client: JellyfinClient) : ServerApi {

    override val kind: ServerKind = ServerKind.JELLYFIN

    /**
     * Jellyfin servers on the local network: the SDK broadcasts "who is JellyfinServer?" on UDP
     * port 7359 and emits each reply. [window] caps the whole search (the SDK alone can take ~8s);
     * its blocking listen may take up to one more 500ms listen to wind down.
     */
    override fun discover(window: Duration): Flow<ApiResult<DiscoveredServer>> = channelFlow {
        try {
            withTimeoutOrNull(window) {
                client.jellyfin.discovery.discoverLocalServers().collect {
                    send(ApiResult.Content(DiscoveredServer(id = it.id, name = it.name, address = it.address)))
                }
            }
        } catch (exception: CancellationException) {
            throw exception
        } catch (exception: Exception) {
            with(client) { send(ApiResult.Error(exception.toApiError(address = null))) }
        }
    }

    override suspend fun connect(address: String): ApiResult<ServerInfo> = client.call(address) {
        val url = normalizeServerAddress(address)
        val info = client.apiForSession(url).systemApi.getPublicSystemInfo().content
        ServerInfo(name = info.serverName ?: "Jellyfin", version = info.version, baseUrl = url)
    }

    override suspend fun startSignIn(server: ServerInfo?): ApiResult<SignInChallenge> {
        val base = server?.baseUrl ?: return ApiResult.Error(ApiError.NotConnected)
        return client.call(base) {
            val result = client.apiForSession(base).authenticationApi.initiateQuickConnect().content
            SignInChallenge(
                code = result.code,
                pollId = result.secret,
                // The web app's Quick Connect page, where a signed-in user enters the code.
                url = "$base/web/#/quickconnect",
                serverUrl = base,
            )
        }
    }

    override suspend fun checkSignIn(challenge: SignInChallenge): ApiResult<Session?> {
        val base = challenge.serverUrl ?: return ApiResult.Error(ApiError.NotConnected)
        return client.call(base) {
            val api = client.apiForSession(base)
            val state = api.authenticationApi.getQuickConnectState(challenge.pollId).content
            if (!state.authenticated) return@call null

            val result = api.authenticationApi.authenticateWithQuickConnect(challenge.pollId).content
            val token = result.accessToken ?: throw ApiException(ApiError.SignInRejected())
            // The sign-in result carries the whole user, so no extra call for the name.
            Session(baseUrl = base, accessToken = token, user = with(client) { result.user?.toUserProfile(base) })
        }
    }
}
