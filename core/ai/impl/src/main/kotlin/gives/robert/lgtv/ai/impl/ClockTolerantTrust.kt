package gives.robert.lgtv.ai.impl

import android.content.Context
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.time.TrustedTime
import com.google.android.gms.time.TrustedTimeClient
import java.security.KeyStore
import java.security.cert.CertPathValidator
import java.security.cert.CertificateException
import java.security.cert.CertificateFactory
import java.security.cert.PKIXParameters
import java.security.cert.TrustAnchor
import java.security.cert.X509Certificate
import java.util.Date
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocketFactory
import javax.net.ssl.TrustManagerFactory
import javax.net.ssl.X509TrustManager
import kotlin.math.abs
import kotlin.time.Clock
import kotlin.time.Duration.Companion.milliseconds

// HTTPS for the model download on a box whose clock is wrong. A certificate check depends on the
// date: days off and every certificate (or its revocation answer) looks out of date, so the
// download fails. When that happens, the chain is checked again as of the real time, from Google
// Play services' TrustedTime (network time that can't be set on the box).
//
// Only for downloads checked against their SHA-256 afterwards (ModelDownloader): even a connection
// this let through couldn't swap the file. Never for calls that carry a key (Gemini).

private const val TAG = "ClockTolerantTrust"

/** How far the box's clock may be from the real time before the checks are redone at the real time. */
private const val CLOCK_TOLERANCE_MS = 5 * 60 * 1000L

/** How long to wait for TrustedTime's first answer. */
private const val TRUSTED_TIME_WAIT_SECONDS = 10L

/** The real time from TrustedTime, once Play services has it; null when it can't tell. Call off the main thread. */
internal class TrustedClock(private val context: Context) {
    private val client: TrustedTimeClient? by lazy {
        runCatching { Tasks.await(TrustedTime.createClient(context), TRUSTED_TIME_WAIT_SECONDS, TimeUnit.SECONDS) }
            .onFailure { failure -> Log.w(TAG, "no TrustedTime: ${failure.message}") }
            .getOrNull()
    }

    /** Milliseconds since 1970, by the network's clock; null when unknown. */
    fun nowMillis(): Long? = client?.computeCurrentUnixEpochMillis()
}

/**
 * Checks certificates as the system does; a failure is checked again at [clock]'s real time, but
 * only when the box's clock is wrong. Plug it into an OkHttp client derived from the shared one:
 * ```
 * okHttp.newBuilder().sslSocketFactory(trust.socketFactory(), trust).build()
 * ```
 */
internal class ClockTolerantTrustManager(private val clock: TrustedClock) : X509TrustManager {

    /** The system's own checks (the box's trusted certificate authorities). */
    private val system: X509TrustManager = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
        .apply { init(null as KeyStore?) }
        .trustManagers.filterIsInstance<X509TrustManager>().first()

    /** TLS sockets that check with this. */
    fun socketFactory(): SSLSocketFactory =
        SSLContext.getInstance("TLS").apply { init(null, arrayOf(this@ClockTolerantTrustManager), null) }.socketFactory

    override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {
        try {
            system.checkServerTrusted(chain, authType)
        } catch (failure: CertificateException) {
            val realNow = clock.nowMillis() ?: throw failure
            val boxNow = Clock.System.now().toEpochMilliseconds()
            if (abs(realNow - boxNow) < CLOCK_TOLERANCE_MS) throw failure
            Log.w(TAG, "box clock is ${(boxNow - realNow).milliseconds.inWholeMinutes} min off: checking at the real time")
            checkAt(chain, Date(realNow), failure)
        }
    }

    /** The chain against the system's trusted CAs as of [date]; [original] if it still doesn't hold. */
    private fun checkAt(chain: Array<X509Certificate>, date: Date, original: CertificateException) {
        val anchors = system.acceptedIssuers.map { issuer -> TrustAnchor(issuer, null) }.toSet()
        // The path without the root itself: a trust anchor stands for it.
        val path = CertificateFactory.getInstance("X.509")
            .generateCertPath(chain.filterNot { certificate -> anchors.any { it.trustedCert == certificate } })
        val parameters = PKIXParameters(anchors).apply {
            this.date = date
            // Revocation answers carry their own dates, which a wrong clock also breaks; the
            // download's SHA-256 check stands in for them.
            isRevocationEnabled = false
        }
        try {
            CertPathValidator.getInstance("PKIX").validate(path, parameters)
        } catch (exception: Exception) {
            throw original
        }
    }

    override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = system.checkClientTrusted(chain, authType)

    override fun getAcceptedIssuers(): Array<X509Certificate> = system.acceptedIssuers
}
