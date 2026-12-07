package gives.robert.lgtv.feature.moviedetails.impl.details

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Icon
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.RemoteImage
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.glass.CircleGlassButton
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.PanelSize
import gives.robert.lgtv.ui.glass.onBackgroundColor
import gives.robert.lgtv.ui.playback.PlaybackChips
import gives.robert.lgtv.ui.playback.PlaybackChoices
import gives.robert.lgtv.ui.playback.PlaybackOptionsSheet
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.playback.PlaybackSummary
import gives.robert.lgtv.ui.rememberRemoteBitmap
import gives.robert.lgtv.ui.shelf.CardFactsRow
import gives.robert.lgtv.ui.shelf.NoScroll
import gives.robert.lgtv.ui.shelf.PeopleRow
import gives.robert.lgtv.ui.shelf.StandardRow
import gives.robert.lgtv.ui.shelf.StillRow
import gives.robert.lgtv.ui.shelf.scrollsTo
import gives.robert.lgtv.feature.moviedetails.impl.ActionButtons
import gives.robert.lgtv.feature.moviedetails.impl.Backdrop
import gives.robert.lgtv.feature.moviedetails.impl.CommonSenseSheet
import gives.robert.lgtv.feature.moviedetails.impl.FactsLine
import gives.robert.lgtv.feature.moviedetails.impl.Overview
import gives.robert.lgtv.feature.moviedetails.impl.OverviewSheet
import gives.robert.lgtv.feature.moviedetails.impl.TitleArt
import gives.robert.lgtv.feature.moviedetails.impl.LinkPageSheet

/** The gap at the screen's edges. */
private val Edge = 48.dp

/** How much of the width the description takes (the rest of the header uses all of it). */
private const val OVERVIEW_WIDTH = 0.55f

/**
 * Presentational only (state in, no sink): a movie's details page. Loading shows the departure
 * board; once loaded, the backdrop at the top right, the header (title art, facts, overview, what
 * will play, buttons) and the shelves. Sheets (full overview, media info, an option to pick)
 * open over it in their own windows.
 */
@Composable
fun MovieDetailsScreen(state: MovieDetailsState, hazeState: HazeState, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize()) {
        val info = state.itemInfo
        val error = state.error
        val loading = state.loadingMessage
        when {
            info != null -> DetailsContent(info, state, hazeState)
            error != null -> ScreenError("Couldn't load: $error")
            loading != null -> ScreenLoading(loading, hazeState)
        }
    }
}

/** The loaded page: backdrop, the scrolling header and shelves, and whichever sheet is open. */
@Composable
private fun BoxScope.DetailsContent(info: MovieItemInfo, state: MovieDetailsState, hazeState: HazeState) {
    // Which setting's options are being picked (a chip opens it); the screen's own state.
    var picking by remember { mutableStateOf<PlaybackSetting?>(null) }

    Backdrop(info.artwork.backdrop ?: info.artwork.wide)
    DetailsList(info, state, hazeState, onOpenPlayback = { picking = it })

    picking?.let { PlaybackOptionsSheet(it, state.playback, onDismiss = { picking = null }) }
    if (state.sheets.overviewOpen) OverviewSheet(info, onDismiss = state.sheets.onCloseOverview)
    state.commonSense?.takeIf { state.sheets.commonSenseOpen }?.let { review -> CommonSenseSheet(review, onDismiss = state.sheets.onCloseCommonSense) }
    state.sheets.linkPage?.let { sheet -> LinkPageSheet(sheet) }
    if (state.sheets.mediaInfoOpen) {
        MediaInfoSheet(
            state.playback,
            onDismiss = state.sheets.onCloseMediaInfo,
            onOpen = { setting ->
                state.sheets.onCloseMediaInfo()
                picking = setting
            },
        )
    }
}

/**
 * The header, then a row per shelf. Scrolls by section: focus anywhere in the header shows the
 * page from the very top, focus in a shelf scrolls the whole shelf (title, cards, captions) in.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun DetailsList(
    info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    onOpenPlayback: (PlaybackSetting) -> Unit,
) {
    val listState = rememberLazyListState()
    // No automatic scrolling: each section scrolls itself into place when focused (scrollsTo).
    CompositionLocalProvider(LocalBringIntoViewSpec provides NoScroll) {
        LazyColumn(Modifier.fillMaxSize(), state = listState, contentPadding = PaddingValues(bottom = Edge)) {
            item(key = "header", contentType = "header") {
                Header(info, state, hazeState, onOpenPlayback, Modifier.scrollsTo(listState, 0))
            }
            state.shelves.entries.forEachIndexed { index, (shelf, content) ->
                item(key = shelf.name, contentType = content::class.simpleName) {
                    Shelf(shelf.title(), content, Modifier.padding(top = 16.dp).scrollsTo(listState, index + 1))
                }
            }
        }
    }
}

/** A shelf in the row made for what it holds: faces, stills, or title cards like Home's. */
@Composable
private fun Shelf(title: String, content: ShelfContent, modifier: Modifier) {
    when (content) {
        is ShelfContent.People -> PeopleRow(title, content.people, modifier)
        is ShelfContent.Stills -> StillRow(title, content.stills, modifier)
        is ShelfContent.Titles -> StandardRow(title, content.titles, modifier, changesBackdrop = false)
    }
}

/** The top of the page: title art, facts, overview, what will play, buttons. */
@Composable
private fun Header(
    info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    onOpenPlayback: (PlaybackSetting) -> Unit,
    modifier: Modifier = Modifier,
) {
    // Only the description keeps to the left part of the screen (lines that long are hard to read);
    // the facts, what will play and the buttons spread across, so nothing gets squeezed.
    Column(
        modifier.padding(start = Edge, top = Edge, end = Edge, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        TitleArt(info.title, info.artwork.logo)
        FactsLine(info, state.commonSense, state.ownAge, onCommonSense = state.onCommonSense)
        info.overview?.let { Overview(it, info.onShowFullDescription, Modifier.fillMaxWidth(OVERVIEW_WIDTH)) }
        // What will play: 4K HDR10 (HEVC)  🔈 English (DTS 5.1)  ▭ Off
        // A show has none (its episodes have the files).
        if (state.playback.values.any { choice -> choice.selected != null }) PlaybackChips(state.playback, onOpen = onOpenPlayback)
        ActionButtons(state.actions.buttons, hazeState)
        state.actions.notice?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = onBackgroundColor().copy(alpha = 0.8f)) }
    }
}

/** What will play, in full; OK on a line opens its options ([onOpen]). */
@Composable
private fun MediaInfoSheet(playback: PlaybackChoices, onDismiss: () -> Unit, onOpen: (PlaybackSetting) -> Unit) {
    GlassSheet(onDismiss) {
        val focus = remember { FocusRequester() }
        Text("Media info", style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        PlaybackSummary(playback, onOpen = onOpen, modifier = Modifier.focusRequester(focus))
        SideEffect(Unit) { runCatching { focus.requestFocus() } }
    }
}

private fun DetailsShelf.title(): String = when (this) {
    DetailsShelf.Episodes -> "Episodes"
    DetailsShelf.CastAndCrew -> "Cast & crew"
    DetailsShelf.Chapters -> "Chapters"
    DetailsShelf.Extras -> "Extras"
    DetailsShelf.MoreLikeThis -> "More like this"
}
