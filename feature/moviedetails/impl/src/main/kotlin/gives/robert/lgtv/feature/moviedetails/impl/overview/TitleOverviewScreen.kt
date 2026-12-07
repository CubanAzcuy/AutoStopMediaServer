package gives.robert.lgtv.feature.moviedetails.impl.overview

import gives.robert.lgtv.ui.glass.TimeUpPopup
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.glass.onBackgroundColor
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.feature.moviedetails.impl.ActionButtons
import gives.robert.lgtv.feature.moviedetails.impl.Backdrop
import gives.robert.lgtv.feature.moviedetails.impl.FactsRow
import gives.robert.lgtv.feature.moviedetails.impl.Overview
import gives.robert.lgtv.feature.moviedetails.impl.OverviewSheet
import gives.robert.lgtv.feature.moviedetails.impl.TitleArt
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieItemInfo

/** How much of the width the description takes. */
private const val DESCRIPTION_WIDTH = 0.55f

/**
 * Presentational only: an age-limited account's overview. The backdrop, then, low on the left:
 * the title art, the facts with the age badge, the description, the buttons (Play first, focused).
 * OK on the description opens all of it.
 */
@Composable
fun TitleOverviewScreen(state: TitleOverviewState, hazeState: HazeState, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize()) {
        val info = state.info
        val error = state.error
        val loading = state.loadingMessage
        when {
            info != null -> OverviewContent(info, state, hazeState)
            error != null -> ScreenError("Couldn't load: $error")
            loading != null -> ScreenLoading(loading, hazeState)
        }
        TimeUpPopup(state.timeUp)
    }
}

@Composable
private fun BoxScope.OverviewContent(info: MovieItemInfo, state: TitleOverviewState, hazeState: HazeState) {
    Backdrop(info.artwork.backdrop ?: info.artwork.wide)
    Column(
        Modifier.align(Alignment.BottomStart).padding(start = 48.dp, end = 48.dp, bottom = 56.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        TitleArt(info.title, info.artwork.logo)
        // Not focusable here: no breakdown or linking from a sub account.
        FactsRow(info, state.review, state.ownAge)
        info.overview?.let { Overview(it, info.onShowFullDescription, Modifier.fillMaxWidth(DESCRIPTION_WIDTH)) }
        ActionButtons(state.buttons, hazeState)
        state.timeNote?.let { Text(it, style = MaterialTheme.typography.titleMedium, color = onBackgroundColor()) }
    }
    if (state.overviewOpen) OverviewSheet(info, onDismiss = state.onCloseOverview)
}
