package gives.robert.lgtv.sdk.api

import kotlinx.serialization.SerializationException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.net.ConnectException
import java.net.SocketTimeoutException
import javax.net.ssl.SSLHandshakeException

class ApiErrorTest {

    @Test
    fun statusCodes() {
        assertEquals(ApiError.Unauthorized, ApiError.fromStatus(401))
        assertEquals(ApiError.Forbidden, ApiError.fromStatus(403))
        assertEquals(ApiError.NotFound(), ApiError.fromStatus(404))
        assertEquals(ApiError.ServerError(503), ApiError.fromStatus(503))
        assertEquals(ApiError.HttpStatus(418), ApiError.fromStatus(418))
    }

    @Test
    fun networkExceptionsAreFoundInTheCauseChain() {
        assertTrue(ApiError.fromNetwork(ConnectException("refused"), "http://x") is ApiError.Unreachable)
        assertTrue(ApiError.fromNetwork(SSLHandshakeException("bad cert")) is ApiError.InsecureConnection)
        assertTrue(ApiError.fromNetwork(SerializationException("bad json")) is ApiError.InvalidResponse)
        // A specific cause beats the generic IOException wrapping it.
        assertTrue(ApiError.fromNetwork(IOException("wrapped", SocketTimeoutException())) is ApiError.Timeout)
        assertTrue(ApiError.fromNetwork(RuntimeException(IOException("eof"))) is ApiError.Unreachable)
        assertNull(ApiError.fromNetwork(IllegalStateException("nope")))
    }

    @Test
    fun resultHelpers() {
        val ok: ApiResult<Int> = ApiResult.Content(2)
        val bad: ApiResult<Int> = ApiResult.Error(ApiError.Unauthorized)
        assertEquals(4, ok.map { it * 2 }.contentOrNull())
        assertNull(bad.map { it * 2 }.contentOrNull())
        assertEquals(ApiError.Unauthorized, bad.then { ApiResult.Content(it + 1) }.errorOrNull())
        assertEquals(ApiError.Unauthorized, runCatching { bad.getOrThrow() }.exceptionOrNull().let { (it as ApiException).error })
    }
}
