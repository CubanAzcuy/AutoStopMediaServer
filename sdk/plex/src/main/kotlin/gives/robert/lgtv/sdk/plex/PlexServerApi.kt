package gives.robert.lgtv.sdk.plex

import android.util.Log
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiException
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.server.AccountServer
import gives.robert.lgtv.sdk.api.server.ServerApi
import gives.robert.lgtv.sdk.api.server.ServerInfo
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.sdk.api.server.ServerSignIn
import gives.robert.lgtv.sdk.api.server.Session
import gives.robert.lgtv.sdk.api.server.SignInChallenge
import gives.robert.lgtv.sdk.api.server.SignInFlow
import gives.robert.lgtv.sdk.api.server.normalizeServerAddress
import gives.robert.lgtv.sdk.plex.http.IdentityContainer
import gives.robert.lgtv.sdk.plex.http.PLEX_TV_BASE
import gives.robert.lgtv.sdk.plex.http.PlexConnection
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.withTimeout
import kotlin.time.Duration.Companion.seconds

/**
 * Reaching a Plex server and signing in. Account first: the PIN signs in the plex.tv account,
 * which then lists its servers ([accountServers]). Stateless.
 */
class PlexServerApi(private val client: PlexClient) : ServerApi {

    override val kind: ServerKind = ServerKind.PLEX

    /** Plex sign-in is for the account, which then lists its servers: no address needed. */
    override val signInFlow: SignInFlow = SignInFlow.AccountFirst

    override suspend fun connect(address: String): ApiResult<ServerInfo> = client.call(address) {
        val base = normalizeServerAddress(address)
        val system = client.plex.createApi(baseUrl = base).systemApi
        val identity = system.getIdentity().content
        // The name needs a token on most servers; before sign-in it's only there if the server
        // allows its local network without one.
        val name = try {
            system.getServerRoot().content.friendlyName
        } catch (exception: CancellationException) {
            throw exception
        } catch (_: Exception) {
            null
        }
        ServerInfo(name = name ?: UNNAMED_SERVER, version = identity.version, baseUrl = base)
    }

    /** The PIN is for the account wherever it's started; [server] only says where the session points after. */
    override suspend fun startSignIn(server: ServerInfo?): ApiResult<SignInChallenge> = client.call(server?.baseUrl) {
        val pin = client.plex.createApi().authenticationApi.createPin().content
        SignInChallenge(code = pin.code, pollId = pin.id.toString(), url = LINK_URL, serverUrl = server?.baseUrl)
    }

    override suspend fun checkSignIn(challenge: SignInChallenge): ApiResult<Session?> = with(client) {
        call(challenge.serverUrl) {
            val pin = plex.createApi().authenticationApi.getPin(challenge.pollId.toLong()).content
            val token = pin.authToken?.takeIf { it.isNotBlank() } ?: return@call null
            // The PIN only hands back a token; ask plex.tv whose it is.
            val account = plex.createApi(accessToken = token).userApi.getAccount().content
            // Account first (no server yet): the session is for plex.tv until one is picked.
            Session(baseUrl = challenge.serverUrl ?: PLEX_TV_BASE, accessToken = token, user = account.toUserProfile())
        }
    }

    override suspend fun accountServers(account: Session): ApiResult<List<AccountServer>> = client.call(PLEX_TV_BASE) {
        client.plex.createApi(accessToken = account.accessToken).resourcesApi.getResources().content
            .filter { it.isServer && it.clientIdentifier.isNotBlank() }
            .map { resource ->
                AccountServer(
                    id = resource.clientIdentifier,
                    name = resource.name.ifBlank { UNNAMED_SERVER },
                    owned = resource.owned,
                    addresses = resource.connections.orEmpty().bestFirst(),
                    // Shared servers have their own token; owned ones take the account's.
                    accessToken = resource.accessToken ?: account.accessToken,
                )
            }
    }

    override suspend fun connect(account: Session, server: AccountServer): ApiResult<ServerSignIn> =
        client.call(server.name) {
            for (address in server.addresses) {
                val identity = reach(address, server.accessToken) ?: continue
                return@call ServerSignIn(
                    server = ServerInfo(name = server.name, version = identity.version, baseUrl = address),
                    session = Session(baseUrl = address, accessToken = server.accessToken, user = account.user),
                )
            }
            throw ApiException(ApiError.Unreachable(server.name))
        }

    /** The server's identity at [address], or null if it doesn't answer within [REACH_TIMEOUT]. */
    private suspend fun reach(address: String, token: String): IdentityContainer? = try {
        withTimeout(REACH_TIMEOUT) {
            client.plex.createApi(baseUrl = address, accessToken = token).systemApi.getIdentity().content
        }
    } catch (_: TimeoutCancellationException) {
        Log.i(PlexClient.TAG, "no answer within $REACH_TIMEOUT from ${address.redacted()}")
        null
    } catch (exception: CancellationException) {
        throw exception
    } catch (exception: Exception) {
        Log.i(PlexClient.TAG, "can't reach ${address.redacted()}: $exception")
        null
    }

    /** The address's kind and port for the log, not the host (a plex.direct name has the IP in it). */
    private fun String.redacted(): String = replace(Regex("//[^/:]+"), "//…")

    /**
     * Addresses to try, best first: same network, then over the internet, then Plex's relay
     * (slow). Same-network ones also get a plain http://ip:port fallback, for networks whose DNS
     * blocks *.plex.direct names.
     */
    private fun List<PlexConnection>.bestFirst(): List<String> {
        val ordered = sortedBy { connection ->
            when {
                connection.local && !connection.relay -> 0
                !connection.relay -> 1
                else -> 2
            }
        }
        return buildList {
            for (connection in ordered) {
                if (connection.uri.isNotBlank()) add(connection.uri)
                if (connection.local && !connection.relay && connection.address.isNotBlank()) add("http://${connection.address}:${connection.port}")
            }
        }.distinct()
    }

    private companion object {
        /** Where the user types the sign-in code. */
        const val LINK_URL = "https://plex.tv/link"

        /** For a server that doesn't give its name. */
        const val UNNAMED_SERVER = "Plex server"

        /** How long one address gets to answer in connect(account, server) before the next is tried. */
        val REACH_TIMEOUT = 4.seconds
    }
}
