package gives.robert.lgtv.ai.impl

import android.os.StatFs
import gives.robert.lgtv.network.downloadClient
import io.ktor.client.request.header
import io.ktor.client.request.prepareGet
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.utils.io.readAvailable
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import java.io.File
import java.io.RandomAccessFile
import java.security.MessageDigest
import kotlin.coroutines.coroutineContext

/**
 * Downloads a [ModelSpec] into [directory]: to a ".part" file first (a stopped download carries
 * on from where it got to), then checks its size and SHA-256 and only then names it
 * [ModelSpec.fileName]. On the app's shared OkHttp client, with [trust]'s certificate checks
 * (they cope with a box whose clock is wrong).
 */
internal class ModelDownloader(
    private val directory: File,
    trust: ClockTolerantTrustManager,
    /** The app's shared client: the download derives from it (same pool), with [trust]'s checks. */
    okHttp: OkHttpClient,
) {

    companion object {
        private const val BUFFER_BYTES = 256 * 1024
    }

    private val http = downloadClient(okHttp.newBuilder().sslSocketFactory(trust.socketFactory(), trust).build())

    /** The finished file, if it's been downloaded and checked. */
    fun downloaded(spec: ModelSpec): File? = File(directory, spec.fileName).takeIf { file -> file.length() == spec.sizeBytes }

    /** Why [spec] can't be downloaded for lack of space; null when there's room. */
    fun shortOfSpace(spec: ModelSpec): String? {
        directory.mkdirs()
        // What the download carries on from, and the older models it deletes first.
        val reusable = directory.listFiles().orEmpty()
            .filter { file -> file.name == spec.fileName + ".part" || !file.name.startsWith(spec.fileName) }
            .sumOf { file -> file.length() }
        return spaceShortfall(spec.sizeBytes, reusable, StatFs(directory.path).availableBytes)
    }

    /** Downloads [spec] (or finishes it), calling [onProgress] with 0–1 as it goes; returns the checked file. */
    suspend fun download(spec: ModelSpec, onProgress: (Float) -> Unit): File = withContext(Dispatchers.IO) {
        downloaded(spec)?.let { finished -> return@withContext finished }
        directory.mkdirs()
        // An older model (another file) only takes space now: it's never used again.
        directory.listFiles()?.filter { file -> !file.name.startsWith(spec.fileName) }?.forEach { file -> file.delete() }
        val partial = File(directory, spec.fileName + ".part")
        if (partial.length() > spec.sizeBytes) partial.delete()
        fetchInto(partial, spec, onProgress)
        check(partial.length() == spec.sizeBytes) { "download stopped at ${partial.length()} of ${spec.sizeBytes} bytes" }
        if (sha256Of(partial) != spec.sha256) {
            partial.delete()
            error("downloaded file doesn't match its checksum")
        }
        val finished = File(directory, spec.fileName)
        check(partial.renameTo(finished)) { "couldn't move the download into place" }
        finished
    }

    /** Appends what's missing to [partial] (a Range request from its current length). */
    private suspend fun fetchInto(partial: File, spec: ModelSpec, onProgress: (Float) -> Unit) {
        val already = partial.length()
        if (already == spec.sizeBytes) return
        http.prepareGet(spec.url) {
            if (already > 0) header(HttpHeaders.Range, "bytes=$already-")
        }.execute { response ->
            val resumed = response.status == HttpStatusCode.PartialContent
            check(resumed || response.status == HttpStatusCode.OK) { "server said ${response.status.value}" }
            var written = if (resumed) already else 0L
            RandomAccessFile(partial, "rw").use { output ->
                output.setLength(written)
                output.seek(written)
                val channel = response.bodyAsChannel()
                val buffer = ByteArray(BUFFER_BYTES)
                while (!channel.isClosedForRead) {
                    coroutineContext.ensureActive()
                    val read = channel.readAvailable(buffer)
                    if (read < 0) break
                    if (read == 0) continue
                    output.write(buffer, 0, read)
                    written += read
                    onProgress(written.toFloat() / spec.sizeBytes)
                }
            }
        }
    }

    private fun sha256Of(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(BUFFER_BYTES)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { byte -> "%02x".format(byte) }
    }
}
