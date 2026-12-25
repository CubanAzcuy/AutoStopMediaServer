package gives.robert.lgtv.ui

import android.content.Context
import android.graphics.Bitmap
import android.util.LruCache
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import com.bumptech.glide.Glide
import com.bumptech.glide.integration.compose.ExperimentalGlideComposeApi
import com.bumptech.glide.integration.compose.GlideImage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runInterruptible
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import kotlin.time.Duration.Companion.seconds
import com.bumptech.glide.integration.compose.placeholder as glidePlaceholder

/** Memory for decoded pictures ([rememberRemoteBitmap]): 24 MB, the least recently used go first. */
private const val DECODED_CACHE_BYTES = 24 * 1024 * 1024

/** How long [loadRemoteBitmap] waits for one picture before giving up. */
private val BITMAP_LOAD_TIMEOUT = 15.seconds

/**
 * Pictures already decoded, by URL and size. A list item that scrolls away forgets its picture;
 * coming back, it draws this copy at once instead of starting blank and decoding again.
 */
private val decoded = object : LruCache<String, ImageBitmap>(DECODED_CACHE_BYTES) {
    override fun sizeOf(key: String, value: ImageBitmap) = value.width * value.height * 4
}

/**
 * An image from a URL (an avatar, poster or backdrop from the server), loaded with Glide: decoded
 * off the main thread, scaled to the size it's drawn at, and cached in memory and on disk.
 *
 * ```
 * RemoteImage(user.imageUrl, contentDescription = user.userName, modifier = Modifier.size(96.dp).clip(CircleShape))
 * ```
 *
 * [placeholder] shows while loading, and stays when [url] is null or fails to load (a user with
 * no avatar, a server that's off). Pass your own to show e.g. the user's initial instead of the
 * default faint fill. Picture URLs carry no token: the shared HTTP client adds the signed-in
 * server's headers.
 */
@OptIn(ExperimentalGlideComposeApi::class)
@Composable
fun RemoteImage(
    url: String?,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    placeholder: @Composable () -> Unit = { RemoteImageDefaults.Placeholder() },
) {
    // Made once per placeholder: a new one on every recomposition is a new Glide request, which
    // restarts the load and shows the placeholder for a frame (pictures blinked whenever the
    // screen recomposed, e.g. each time focus moved and the background changed).
    val glideLoading = remember(placeholder) { glidePlaceholder(placeholder) }
    GlideImage(
        model = url,
        contentDescription = contentDescription,
        modifier = modifier,
        contentScale = contentScale,
        loading = glideLoading,
        failure = glideLoading,
    )
}

/**
 * The picture at [url] as an [ImageBitmap], for code that needs the pixels rather than an image
 * on screen: e.g. a poster as the glass background (`BackgroundImage(poster) { … }`), whose
 * colours tint the glass. Null while loading, if [url] is null, or if it fails.
 *
 * Loaded through Glide (same caches as [RemoteImage]) at most [maxWidth] × [maxHeight], off the
 * main thread. The bitmap is copied out of Glide's pool, so it stays valid after Glide moves on.
 * In a lazy row's items, pass [context] read once by the row rather than looking it up per item.
 */
@Composable
fun rememberRemoteBitmap(
    url: String?,
    maxWidth: Int = 1920,
    maxHeight: Int = 1080,
    context: Context = LocalContext.current.applicationContext,
): ImageBitmap? {
    val key = url?.let { "$it@${maxWidth}x$maxHeight" }
    // Keyed by the picture, so a reused list slot never shows the previous item's for a frame.
    val bitmap = remember(key) { mutableStateOf(key?.let { decoded[it] }) }
    LaunchedEffect(key) {
        if (url == null || key == null || bitmap.value != null) return@LaunchedEffect
        bitmap.value = loadRemoteBitmap(context, url, maxWidth, maxHeight)?.also { decoded.put(key, it) }
    }
    return bitmap.value
}

/**
 * The picture at [url], decoded at most [maxWidth] × [maxHeight] on the IO thread, through Glide:
 * its disk cache means no download when a card already showed this URL. Null if it fails or takes
 * longer than [BITMAP_LOAD_TIMEOUT]; cancelling stops the wait and the load. The bitmap is copied
 * out of Glide's pool, so it stays valid after Glide moves on.
 */
suspend fun loadRemoteBitmap(context: Context, url: String, maxWidth: Int, maxHeight: Int): ImageBitmap? =
    runInterruptible(Dispatchers.IO) {
        val glide = Glide.with(context.applicationContext)
        val target = glide.asBitmap().load(url).submit(maxWidth, maxHeight)
        try {
            target.get(BITMAP_LOAD_TIMEOUT.inWholeMilliseconds, TimeUnit.MILLISECONDS)
                .copy(Bitmap.Config.ARGB_8888, false)
                ?.asImageBitmap()
        } catch (_: ExecutionException) {
            null
        } catch (_: TimeoutException) {
            null
        } finally {
            glide.clear(target)
        }
    }

object RemoteImageDefaults {
    /** A faint fill, so an empty image slot still reads as a shape on glass. */
    @Composable
    fun Placeholder() {
        Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.12f)))
    }
}
