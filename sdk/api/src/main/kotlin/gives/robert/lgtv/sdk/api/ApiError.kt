package gives.robert.lgtv.sdk.api

import io.ktor.client.network.sockets.ConnectTimeoutException
import io.ktor.client.plugins.HttpRequestTimeoutException
import kotlinx.serialization.SerializationException
import java.io.IOException
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import javax.net.ssl.SSLException

/**
 * Why a server API call failed. Same types for every server (Jellyfin, Plex), so screens
 * handle errors once. [message] is a plain English description, fine for logs or a fallback.
 */
sealed interface ApiError {
    val message: String

    // --- before reaching the server ---

    /** A sign-in or session call was made before `connect()` succeeded. A bug in the caller. */
    data object NotConnected : ApiError {
        override val message = "Not connected to a server yet"
    }

    /** The address couldn't be reached: wrong host/port, server off, or no network. */
    data class Unreachable(val address: String?, val cause: Throwable? = null) : ApiError {
        override val message = "Couldn't reach ${address ?: "the server"}"
    }

    /** The server took too long to answer. */
    data class Timeout(val cause: Throwable? = null) : ApiError {
        override val message = "The server took too long to respond"
    }

    /** HTTPS failed: no HTTPS on that port, or a bad / self-signed certificate. */
    data class InsecureConnection(val cause: Throwable? = null) : ApiError {
        override val message = "Couldn't make a secure connection"
    }

    // --- the server answered, with an error ---

    /** 401: the token is missing, wrong or expired. Sign in again. */
    data object Unauthorized : ApiError {
        override val message = "Signed out — please sign in again"
    }

    /** 403: signed in, but this user may not do that. */
    data object Forbidden : ApiError {
        override val message = "This account isn't allowed to do that"
    }

    /** 404, or the item/address isn't there. [what] says what was looked for, when known. */
    data class NotFound(val what: String? = null) : ApiError {
        override val message = "${what ?: "That"} wasn't found"
    }

    /** 5xx: the server itself failed. */
    data class ServerError(val status: Int) : ApiError {
        override val message = "The server had a problem ($status)"
    }

    /** Any other non-2xx status. */
    data class HttpStatus(val status: Int) : ApiError {
        override val message = "The server returned $status"
    }

    /** The reply wasn't what we expected (not a media server, or an unsupported version). */
    data class InvalidResponse(val cause: Throwable? = null) : ApiError {
        override val message = "The server sent a reply we couldn't read"
    }

    // --- sign-in ---

    /** Sign-in finished but gave no token: wrong PIN/password, or the code was rejected. */
    data class SignInRejected(val user: String? = null) : ApiError {
        override val message = if (user != null) "Couldn't sign in as $user" else "Sign-in was rejected"
    }

    // --- anything else ---

    /** The server can't do this at all (e.g. favourites on Plex). [what] says what was asked for. */
    data class NotSupported(val what: String) : ApiError {
        override val message = "This server can't $what"
    }

    data class Unknown(val cause: Throwable) : ApiError {
        override val message = cause.message ?: cause::class.simpleName ?: "Something went wrong"
    }

    companion object {
        /** The error for an HTTP [status] outside 2xx. */
        fun fromStatus(status: Int, what: String? = null): ApiError = when (status) {
            401 -> Unauthorized
            403 -> Forbidden
            404 -> NotFound(what)
            in 500..599 -> ServerError(status)
            else -> HttpStatus(status)
        }

        /**
         * The error for a network/parsing exception that any HTTP client can throw, searching
         * [error]'s cause chain. Null when nothing matches, so a server can map its own types first.
         */
        fun fromNetwork(error: Throwable, address: String? = null): ApiError? {
            val chain = generateSequence(error) { it.cause }.take(8).toList()
            // Specific types anywhere in the chain win over a generic IOException wrapper.
            return chain.firstNotNullOfOrNull { cause ->
                when (cause) {
                    is SocketTimeoutException,
                    is ConnectTimeoutException,
                    is HttpRequestTimeoutException -> Timeout(error)
                    is SSLException -> InsecureConnection(error)
                    is UnknownHostException,
                    is ConnectException,
                    is NoRouteToHostException -> Unreachable(address, error)
                    is SerializationException -> InvalidResponse(error)
                    else -> null
                }
            } ?: chain.firstOrNull { it is IOException }?.let { Unreachable(address, error) }
        }
    }
}

/** Carries an [ApiError] through code that throws, e.g. [getOrThrow], or inside a server's own calls. */
class ApiException(val error: ApiError) : Exception(error.message, (error as? ApiError.Unknown)?.cause)
