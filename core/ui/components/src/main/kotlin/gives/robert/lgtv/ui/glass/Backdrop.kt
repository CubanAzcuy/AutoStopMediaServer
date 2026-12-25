package gives.robert.lgtv.ui.glass

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import gives.robert.lgtv.ui.loadRemoteBitmap
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.debounce
import kotlin.time.Duration.Companion.milliseconds

/** The focused item: its id, and the picture to take colours from. */
data class FocusedItem(val id: String, val imageUrl: String?)

/**
 * Which item is in focus, and its colours, so the background can follow focus. One for the app:
 * MainActivity creates it, provides it as [LocalBackdrop], and runs [watchFocus] in a LaunchedEffect.
 *
 * ```
 * card gets focus → focus(id, url) → focused        (step 1–3: recorded, no work)
 * watchFocus: focused settles → cache or tiny decode → colors   (step 4–5)
 * the background reads colors                        (step 6)
 * ```
 */
@Stable
class Backdrop {
    private companion object {
        /** How long focus must stay on one item before the background follows it. */
        val SETTLE = 200.milliseconds
    }

    /**
     * Each picture's colours once worked out, so it's only ever sampled once. By its address, not
     * the item's id: two servers can use the same ids.
     */
    val cache = BackdropColorCache()

    /** The item in focus, or null for the default background. Watched by [watchFocus]. */
    var focused: FocusedItem? by mutableStateOf(null)
        private set

    /** The colours to show: the settled focused item's, or null for the default background. */
    var colors: GlassColors? by mutableStateOf(null)
        private set

    /** A card got focus (called from [showsInBackdrop]). Only records it. */
    fun focus(id: String, imageUrl: String?) {
        focused = FocusedItem(id, imageUrl)
    }

    /** Back to the default background (e.g. Settings, which has no items). */
    fun clear() {
        focused = null
    }

    /**
     * Keeps [colors] in step with [focused]: waits for focus to settle, then uses the cache, or works
     * the colours out once. Runs until cancelled, so call it from a LaunchedEffect (it does no work
     * during composition, and stops when the screen goes).
     */
    @OptIn(FlowPreview::class)
    suspend fun watchFocus(context: Context) {
        snapshotFlow { focused }                         // each time a card calls focus()…
            .debounce(SETTLE)                            // …wait until focus stops moving
            .collectLatest { item ->                     // a newer item cancels work for an older one
                if (item == null) {
                    colors = null
                    return@collectLatest
                }
                val url = item.imageUrl ?: return@collectLatest // no picture: keep what's showing
                colors = cache[url]                      // seen before: instant
                    ?: findColors(context, url)          // first time: work it out
                    ?: return@collectLatest              // it didn't load: keep what's showing
            }
    }

    /** First time for this picture: a tiny copy of it → its 25 colours → into the cache. */
    private suspend fun findColors(context: Context, url: String): GlassColors? {
        // 25 colours don't need more pixels; Glide reads its disk cache if a card already showed this URL.
        val tiny = loadRemoteBitmap(context, url, maxWidth = 96, maxHeight = 54) ?: return null
        return tiny.sampleColors().also { cache[url] = it }
    }

}

/** The app's [Backdrop], provided once in MainActivity. Null in previews and tests (cards then do nothing). */
val LocalBackdrop = staticCompositionLocalOf<Backdrop?> { null }

/**
 * On a card: when it gets focus, the background follows its colours. Only records which item is
 * focused; the work happens in [Backdrop.watchFocus]. Does nothing without a [LocalBackdrop].
 *
 * ```
 * Surface(onClick = …, modifier = Modifier.showsInBackdrop(item.id, item.imageUrl)) { … }
 * ```
 */
@Composable
fun Modifier.showsInBackdrop(id: String, imageUrl: String?): Modifier {
    val backdrop = LocalBackdrop.current ?: return this
    // Only when focus arrives: reacting to it leaving would flicker between cards.
    return onFocusChanged { if (it.isFocused) backdrop.focus(id, imageUrl) }
}
