package gives.robert.lgtv.feature.settings.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.loading.DefaultLoadingPhrases
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Loads the open-source list off the main thread, then shows [AttributionsScreen].
 *
 * [readLibrariesJson] returns the AboutLibraries JSON. The app module supplies it, because the
 * Gradle plugin generates it there as `R.raw.aboutlibraries` from the app's full dependency list.
 * There's no presenter yet, so the loading words come from [phrases] here.
 */
@Composable
fun AttributionsRoute(readLibrariesJson: () -> String, phrases: LoadingPhrases = remember { DefaultLoadingPhrases() }) {
    val openSource by produceState<List<Credit>?>(initialValue = null) {
        value = withContext(Dispatchers.IO) {
            runCatching { openSourceCredits(readLibrariesJson()) }.getOrDefault(emptyList())
        }
    }
    val loading = remember(phrases) { phrases.message(Destination.Settings, BoardAccent.Jellyfin) }
    AttributionsScreen(art = ArtCredits, openSource = openSource, loading = loading.takeIf { openSource == null })
}
