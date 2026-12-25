package gives.robert.lgtv.network

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.Response

/** Headers that mean a request already says who it's from. */
private val AUTH_HEADERS = listOf("Authorization", "X-Plex-Token")

/**
 * The signed-in server's sign-in headers, for requests whose sender doesn't add them itself
 * (pictures: their URLs never carry a token). Sign-in sets them, sign-out clears them.
 */
@SingleIn(AppScope::class)
@Inject
class ServerAuth {

    @Volatile
    private var signedInServer: SignedInServer? = null

    /** From now on requests to [baseUrl]'s scheme, host and port carry [headers]. */
    fun signedIn(baseUrl: String, headers: Map<String, String>) {
        signedInServer = baseUrl.toHttpUrlOrNull()?.let { address -> SignedInServer(address, headers) }
    }

    fun signedOut() {
        signedInServer = null
    }

    /** What a request to [url] needs: nothing unless it goes to the signed-in server. */
    fun headersFor(url: HttpUrl): Map<String, String> {
        val server = signedInServer ?: return emptyMap()
        val sameServer = url.scheme == server.address.scheme && url.host == server.address.host && url.port == server.address.port
        return if (sameServer) server.headers else emptyMap()
    }

    private data class SignedInServer(val address: HttpUrl, val headers: Map<String, String>)
}

/**
 * Adds [ServerAuth]'s headers to requests without their own. A network interceptor, so it looks
 * again at every redirect: the token never follows one to another host.
 */
internal class ServerAuthInterceptor(private val serverAuth: ServerAuth) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        val headers = serverAuth.headersFor(request.url)
        if (headers.isEmpty() || AUTH_HEADERS.any { name -> request.header(name) != null }) return chain.proceed(request)
        val signed = request.newBuilder()
        headers.forEach { (name, value) -> signed.header(name, value) }
        return chain.proceed(signed.build())
    }
}
