package gives.robert.lgtv.network

import okhttp3.HttpUrl.Companion.toHttpUrl
import org.junit.Assert.assertEquals
import org.junit.Test

class ServerAuthTest {

    private val headers = mapOf("X-Plex-Token" to "token-placeholder")
    private val serverAuth = ServerAuth().apply { signedIn("http://plex.example:32400", headers) }

    @Test
    fun requestsToTheSignedInServerGetItsHeaders() {
        assertEquals(headers, serverAuth.headersFor("http://plex.example:32400/library/metadata/1/thumb/2".toHttpUrl()))
    }

    @Test
    fun anotherSchemeHostOrPortGetsNothing() {
        listOf("https://plex.example:32400/a", "http://other.example:32400/a", "http://plex.example:8096/a").forEach { url ->
            assertEquals(emptyMap<String, String>(), serverAuth.headersFor(url.toHttpUrl()))
        }
    }

    @Test
    fun nothingAfterSignOut() {
        serverAuth.signedOut()

        assertEquals(emptyMap<String, String>(), serverAuth.headersFor("http://plex.example:32400/a".toHttpUrl()))
    }
}
