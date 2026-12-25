package gives.robert.lgtv.data.email.impl

import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.InetSocketAddress
import java.util.Base64
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory
import kotlin.time.Duration.Companion.seconds

/**
 * Sends a plain-text email from [address] to itself through Gmail's SMTP server (TLS from the
 * start, port 465), signed in with an app password ([appPassword]). Blocking: call it off the
 * main thread. Throws when Gmail says no.
 */
internal class GmailSender(private val address: String, private val appPassword: String) {

    companion object {
        private const val HOST = "smtp.gmail.com"
        private const val PORT = 465
        private val CONNECT_TIMEOUT = 15.seconds
        private val REPLY_TIMEOUT = 20.seconds
    }

    /** Whether there's an address and password to send with. */
    val configured: Boolean get() = address.isNotBlank() && appPassword.isNotBlank()

    fun send(subject: String, body: String) {
        val socket = SSLSocketFactory.getDefault().createSocket() as SSLSocket
        socket.use {
            connectVerified(socket)
            val reader = BufferedReader(InputStreamReader(socket.inputStream, Charsets.UTF_8))
            val writer = OutputStreamWriter(socket.outputStream, Charsets.UTF_8)

            /** Sends [line] (unless null) and reads the reply; throws unless its code is [expected]. */
            fun step(line: String?, expected: Int) {
                if (line != null) {
                    writer.write("$line\r\n")
                    writer.flush()
                }
                var reply = reader.readLine() ?: error("Gmail closed the connection")
                // Multi-line replies: "250-…" until "250 …".
                while (reply.length > 3 && reply[3] == '-') reply = reader.readLine() ?: break
                check(reply.startsWith(expected.toString())) { "Gmail said: ${reply.take(80)}" }
            }

            step(null, 220)
            step("EHLO hour-glass-tv", 250)
            val credentials = Base64.getEncoder().encodeToString("\u0000$address\u0000${appPassword.replace(" ", "")}".toByteArray())
            step("AUTH PLAIN $credentials", 235)
            step("MAIL FROM:<$address>", 250)
            step("RCPT TO:<$address>", 250)
            step("DATA", 354)
            val message = buildString {
                append("From: Hour Glass TV <$address>\r\n")
                append("To: <$address>\r\n")
                append("Subject: =?UTF-8?B?${Base64.getEncoder().encodeToString(subject.toByteArray())}?=\r\n")
                append("MIME-Version: 1.0\r\n")
                append("Content-Type: text/plain; charset=UTF-8\r\n")
                append("Content-Transfer-Encoding: 8bit\r\n\r\n")
                // A line that's only "." would end the message: double it.
                body.replace("\r\n", "\n").split("\n").forEach { line -> append(if (line.startsWith(".")) ".$line" else line).append("\r\n") }
                append(".")
            }
            step(message, 250)
            runCatching { step("QUIT", 221) }
        }
    }

    /**
     * Connects [socket] to Gmail and checks the certificate is Gmail's: a raw SSLSocket doesn't check
     * the host name by itself on Android, and the password goes over this connection.
     */
    private fun connectVerified(socket: SSLSocket) {
        socket.connect(InetSocketAddress(HOST, PORT), CONNECT_TIMEOUT.inWholeMilliseconds.toInt())
        socket.soTimeout = REPLY_TIMEOUT.inWholeMilliseconds.toInt()
        socket.sslParameters = socket.sslParameters.apply { endpointIdentificationAlgorithm = "HTTPS" }
        socket.startHandshake()
        check(HttpsURLConnection.getDefaultHostnameVerifier().verify(HOST, socket.session)) { "the mail server's certificate isn't $HOST's" }
    }
}
