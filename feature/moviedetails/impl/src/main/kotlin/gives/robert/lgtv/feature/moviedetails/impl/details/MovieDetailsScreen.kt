package gives.robert.lgtv.feature.moviedetails.impl.details

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.feature.main.api.timeUpMessage
import gives.robert.lgtv.feature.moviedetails.impl.ActionButtons
import gives.robert.lgtv.feature.moviedetails.impl.Backdrop
import gives.robert.lgtv.feature.moviedetails.impl.CommonSenseSheet
import gives.robert.lgtv.feature.moviedetails.impl.FactsLine
import gives.robert.lgtv.feature.moviedetails.impl.FactsRow
import gives.robert.lgtv.feature.moviedetails.impl.LinkPageSheet
import gives.robert.lgtv.feature.moviedetails.impl.Overview
import gives.robert.lgtv.feature.moviedetails.impl.OverviewSheet
import gives.robert.lgtv.feature.moviedetails.impl.TitleArt
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.ui.ScreenError
import gives.robert.lgtv.ui.ScreenLoading
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.TimeUpPopup
import gives.robert.lgtv.ui.glass.onBackgroundColor
import gives.robert.lgtv.ui.playback.PlaybackChips
import gives.robert.lgtv.ui.playback.PlaybackChoices
import gives.robert.lgtv.ui.playback.PlaybackOptionsSheet
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.playback.PlaybackSummary
import gives.robert.lgtv.ui.shelf.NoScroll
import gives.robert.lgtv.ui.shelf.PeopleRow
import gives.robert.lgtv.ui.shelf.StandardRow
import gives.robert.lgtv.ui.shelf.StillRow
import gives.robert.lgtv.ui.shelf.rememberInteractive
import gives.robert.lgtv.ui.shelf.scrollsTo

/** The gap at the screen's edges. */
private val Edge = 48.dp

/** How much of the width the description takes (the rest of the header uses all of it). */
private const val OVERVIEW_WIDTH = 0.55f

/**
 * Presentational only (a [Screen] in: its state to draw, its sink for events): a movie's details page. Loading shows the departure
 * board; once loaded, the backdrop at the top right, the header (title art, facts, overview, what
 * will play, buttons) and the shelves. Sheets (full overview, media info, an option to pick)
 * open over it in their own windows.
 */
@Composable
fun MovieDetailsScreen(screen: Screen<MovieDetailsState, SharedEvents>, hazeState: HazeState, modifier: Modifier = Modifier) {
    val state = screen.state
    Box(modifier.fillMaxSize()) {
        val info = state.itemInfo
        val error = state.error
        val loading = state.loadingMessage
        when {
            info != null -> DetailsContent(info, state, screen.eventSink, hazeState)
            error != null -> ScreenError("Couldn't load: $error")
            loading != null -> ScreenLoading(loading, hazeState)
        }
        TimeUpPopup(state.timeUp?.timeUpMessage(), onOk = { screen.eventSink(MovieDetailsEvent.TimeUpOk) })
    }
}

/** The loaded page: backdrop, the scrolling header and shelves, and whichever sheet is open. */
@Composable
private fun BoxScope.DetailsContent(info: MovieItemInfo, state: MovieDetailsState, eventSink: (SharedEvents) -> Unit, hazeState: HazeState) {
    // Which setting's options are being picked (a chip opens it); the screen's own state.
    var picking by remember { mutableStateOf<PlaybackSetting?>(null) }

    Backdrop(info.artwork.backdrop ?: info.artwork.wide)
    DetailsList(info, state, eventSink, hazeState, onOpenPlayback = { picking = it })

    picking?.let { setting ->
        PlaybackOptionsSheet(setting, state.playback, onSelect = { id -> eventSink(MovieDetailsEvent.OptionPicked(setting, id)) }, onDismiss = { picking = null })
    }
    val onClose = { eventSink(MovieDetailsEvent.SheetClosed) }
    when (val sheet = state.sheet) {
        null -> Unit
        DetailsSheet.Overview -> OverviewSheet(info, onDismiss = onClose)
        DetailsSheet.MediaInfo -> MediaInfoSheet(
            state.playback,
            onDismiss = onClose,
            onOpen = { setting ->
                onClose()
                picking = setting
            },
        )
        is DetailsSheet.CommonSense -> CommonSenseSheet(sheet.review, onDismiss = onClose)
        is DetailsSheet.LinkPage -> LinkPageSheet(
            sheet.address,
            sheet.notice,
            onAddressChange = { address -> eventSink(MovieDetailsEvent.LinkAddressChanged(address)) },
            onLookUp = { eventSink(MovieDetailsEvent.LinkLookUpClicked) },
            onClose = onClose,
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
    eventSink: (SharedEvents) -> Unit,
    hazeState: HazeState,
    onOpenPlayback: (PlaybackSetting) -> Unit,
) {
    val listState = rememberLazyListState()
    // No automatic scrolling: each section scrolls itself into place when focused (scrollsTo).
    CompositionLocalProvider(LocalBringIntoViewSpec provides NoScroll) {
        LazyColumn(Modifier.fillMaxSize(), state = listState, contentPadding = PaddingValues(bottom = Edge)) {
            item(key = "header", contentType = "header") {
                Header(info, state, eventSink, hazeState, onOpenPlayback, Modifier.scrollsTo(listState, 0))
            }
            state.shelves.entries.forEachIndexed { index, (shelf, content) ->
                item(key = shelf.name, contentType = content::class.simpleName) {
                    Shelf(shelf, content, eventSink, Modifier.padding(top = 16.dp).scrollsTo(listState, index + 1))
                }
            }
        }
    }
}

/** A shelf in the row made for what it holds: faces, stills, or title cards like Home's. */
@Composable
private fun Shelf(shelf: DetailsShelf, content: ShelfContent, eventSink: (SharedEvents) -> Unit, modifier: Modifier) {
    val title = shelf.title()
    when (content) {
        is ShelfContent.People -> PeopleRow(title, content.people, onClick = { person -> eventSink(MovieDetailsEvent.CardClicked(shelf, content.people.indexOf(person), person.id)) }, modifier)
        is ShelfContent.Stills -> StillRow(title, content.stills, onClick = { still -> eventSink(MovieDetailsEvent.CardClicked(shelf, content.stills.indexOf(still), still.id)) }, modifier)
        is ShelfContent.Titles -> StandardRow(title, rememberInteractive(content.titles) { media -> eventSink(SharedEvents.MediaSelected(media)) }, modifier, changesBackdrop = false)
    }
}

/** The top of the page: title art, facts, overview, what will play, buttons. */
@Composable
private fun Header(
    info: MovieItemInfo,
    state: MovieDetailsState,
    eventSink: (SharedEvents) -> Unit,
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
        // Focusable only when OK would open something: a review's breakdown, or (the owner) linking one.
        if (state.commonSense != null || state.canLinkReview) {
            FactsLine(info, state.commonSense, state.ownAge, onCommonSense = { eventSink(MovieDetailsEvent.CommonSenseClicked) })
        } else {
            FactsRow(info, state.commonSense, state.ownAge)
        }
        info.overview?.let { Overview(it, onShowAll = { eventSink(MovieDetailsEvent.OverviewClicked) }, Modifier.fillMaxWidth(OVERVIEW_WIDTH)) }
        // What will play: 4K HDR10 (HEVC)  🔈 English (DTS 5.1)  ▭ Off
        // A show has none (its episodes have the files).
        if (state.playback.values.any { choice -> choice.selected != null }) PlaybackChips(state.playback, onOpen = onOpenPlayback)
        ActionButtons(state.actions.buttons, onClick = { action -> eventSink(MovieDetailsEvent.ButtonClicked(action)) }, hazeState)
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
