package gives.robert.lgtv.feature.settings.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Loads the open-source list off the main thread, then shows [AttributionsScreen].
 *
 * [readLibrariesJson] returns the AboutLibraries JSON. The app module supplies it, because the
 * Gradle plugin generates it there as `R.raw.aboutlibraries` from the app's full dependency list.
 */
@Composable
fun AttributionsRoute(readLibrariesJson: () -> String) {
    val openSource by produceState<List<Credit>?>(initialValue = null) {
        value = withContext(Dispatchers.IO) {
            runCatching { openSourceCredits(readLibrariesJson()) }.getOrDefault(emptyList())
        }
    }
    AttributionsScreen(art = ArtCredits, openSource = openSource)
}
