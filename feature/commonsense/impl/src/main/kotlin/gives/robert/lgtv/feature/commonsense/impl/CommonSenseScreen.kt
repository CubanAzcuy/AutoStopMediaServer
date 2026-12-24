package gives.robert.lgtv.feature.commonsense.impl

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.ScreenHeader
import gives.robert.lgtv.ui.badge.CommonSenseGreen
import gives.robert.lgtv.ui.badge.CommonSenseMark
import gives.robert.lgtv.ui.badge.OwnAgeRed
import gives.robert.lgtv.ui.glass.AddressSheet
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.GlassTextField
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.palette
import gives.robert.lgtv.ui.playback.ChoiceLine
import gives.robert.lgtv.ui.shelf.LetterRail
import kotlinx.coroutines.launch

private val LineWidth = 720.dp
private val StartPadding = 96.dp
private val SearchWidth = 360.dp

/** Above the title: no top bar here, so less than a usual screen. */
private val HeaderTop = 32.dp

/** Presentational only: Sync now, the titles not found, every title; the link sheet over them. */
@Composable
fun CommonSenseScreen(screen: Screen<CommonSenseState, CommonSenseEvent>) {
    val state = screen.state
    BackHandler { screen.eventSink(CommonSenseEvent.BackPressed) }
    // No top bar: the list and the A–Z rail need the screen's height.
    GeometricBackground(palette = ServerKind.JELLYFIN.palette()) { _ ->
        CommonSenseLines(state, screen.eventSink)
    }
    state.titleSheet?.let { sheet -> TitleActionsSheet(sheet, screen.eventSink) }
    state.agePicker?.let { picker -> OwnAgeSheet(picker, screen.eventSink) }
    state.linkSheet?.let { sheet ->
        AddressSheet(
            title = sheet.title,
            message = "Find its review on commonsensemedia.org and enter the address.",
            address = sheet.address,
            label = "Review address",
            submitLabel = "Look up",
            notice = sheet.notice,
            onAddressChange = { address -> screen.eventSink(CommonSenseEvent.AddressChanged(address)) },
            onSubmit = { screen.eventSink(CommonSenseEvent.LookUpClicked) },
            onDismiss = { screen.eventSink(CommonSenseEvent.SheetClosed) },
        )
    }
}

@Composable
private fun CommonSenseLines(state: CommonSenseState, eventSink: (CommonSenseEvent) -> Unit) {
    val first = remember { FocusRequester() }
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()
    SideEffect(state.loading) { if (!state.loading) runCatching { first.requestFocus() } }
    // Where Every title's first line is in the list: after Sync now, Couldn't find, and its heading.
    val allTitlesStart = 1 + (if (state.couldNotFind.isEmpty()) 0 else 1 + state.couldNotFind.size) + 1
    Row(Modifier.fillMaxSize()) {
        Column(Modifier.weight(1f)) {
            ScreenHeader(
                title = "Common Sense",
                hint = state.notice ?: "Pick any title to add or fix its review, or to set its age yourself",
                top = HeaderTop,
            )
            SearchAndFilters(state, eventSink)
            if (!state.loading) {
                LazyColumn(
                    state = listState,
                    contentPadding = PaddingValues(start = StartPadding, top = 8.dp, bottom = 48.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    item(key = "sync", contentType = "line") {
                        Line(label = "Sync now", detail = state.syncDetail, age = null, onClick = { eventSink(CommonSenseEvent.SyncClicked) }, modifier = Modifier.focusRequester(first))
                    }
                    titleSection("not-found", "Couldn't find (${state.couldNotFind.size})", state.couldNotFind, eventSink)
                    if (state.allTitles.isEmpty()) {
                        val empty = if (state.query.isBlank()) "Your movies and shows show here after a sync" else "Nothing matches \"${state.query}\""
                        item(key = "empty", contentType = "heading") { Heading(empty) }
                    } else {
                        titleSection("all", "Every title (${state.allTitles.size})", state.allTitles, eventSink)
                    }
                }
            }
        }
        // The whole height of the screen, beside everything.
        if (state.allTitles.isNotEmpty()) {
            LetterRail(
                letters = state.letters,
                onJump = { index -> scope.launch { listState.scrollToItem(allTitlesStart + index) } },
                modifier = Modifier.padding(vertical = 24.dp).padding(end = 24.dp),
            )
        }
    }
}

/** The search field, then All / Movies / Shows. */
@Composable
private fun SearchAndFilters(state: CommonSenseState, eventSink: (CommonSenseEvent) -> Unit) {
    Row(
        Modifier.padding(start = StartPadding, top = 8.dp, end = 24.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        GlassTextField(
            value = state.query,
            onValueChange = { query -> eventSink(CommonSenseEvent.QueryChanged(query)) },
            placeholder = "Search titles",
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Text, imeAction = ImeAction.Search),
            modifier = Modifier.width(SearchWidth),
        )
        TitleKind.entries.forEach { kind ->
            FilterPill(kind.label, selected = kind == state.kind, onClick = { eventSink(CommonSenseEvent.KindPicked(kind)) })
        }
    }
}

/** One kind filter: filled when it's the one picked. */
@Composable
private fun FilterPill(label: String, selected: Boolean, onClick: () -> Unit) {
    Surface(
        onClick = onClick,
        shape = ClickableSurfaceDefaults.shape(RoundedCornerShape(50)),
        colors = ClickableSurfaceDefaults.colors(
            containerColor = if (selected) Color.White.copy(alpha = 0.3f) else Color.White.copy(alpha = 0.08f),
            contentColor = Color.White,
            focusedContainerColor = Color.White,
            focusedContentColor = Color.Black,
        ),
    ) {
        Text(label, style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(horizontal = 18.dp, vertical = 10.dp))
    }
}

/** A heading and its titles (nothing when there are none). Keys are prefixed with [section]: a title can be in two. */
private fun LazyListScope.titleSection(section: String, heading: String, titles: List<TitleLine>, eventSink: (CommonSenseEvent) -> Unit) {
    if (titles.isEmpty()) return
    item(key = "$section-heading", contentType = "heading") { Heading(heading) }
    items(titles, key = { line -> "$section-${line.itemId}" }, contentType = { "line" }) { line ->
        Line(label = line.title, detail = line.detail, age = line.age, isOwnAge = line.isOwnAge, onClick = { eventSink(CommonSenseEvent.TitleClicked(line.itemId)) })
    }
}

@Composable
private fun Heading(text: String) {
    Text(text, style = MaterialTheme.typography.titleMedium, color = Color.White.copy(alpha = 0.8f), modifier = Modifier.padding(top = 16.dp, start = 4.dp))
}

/** One line: [label] over [detail], and the badge with [age] at the end when it has one (red when it's your own). */
@Composable
private fun Line(label: String, detail: String?, age: Int?, onClick: () -> Unit, modifier: Modifier = Modifier, isOwnAge: Boolean = false) {
    Surface(
        onClick = onClick,
        modifier = modifier.width(LineWidth),
        shape = ClickableSurfaceDefaults.shape(RoundedCornerShape(16.dp)),
        scale = ClickableSurfaceDefaults.scale(focusedScale = 1.02f),
        colors = ClickableSurfaceDefaults.colors(
            containerColor = Color.White.copy(alpha = 0.08f),
            contentColor = Color.White,
            focusedContainerColor = Color.White,
            focusedContentColor = Color.Black,
        ),
    ) {
        Row(Modifier.padding(horizontal = 18.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(label, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                detail?.let { Text(it, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
            age?.let {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    CommonSenseMark(ringColor = if (isOwnAge) OwnAgeRed else CommonSenseGreen)
                    Text("$it+", style = MaterialTheme.typography.titleMedium)
                }
            }
        }
    }
}

/** The title, the age in use, and what can be done (each a line; the first focused). */
@Composable
private fun TitleActionsSheet(sheet: TitleSheet, eventSink: (CommonSenseEvent) -> Unit) {
    GlassSheet(onDismiss = { eventSink(CommonSenseEvent.SheetClosed) }) {
        val ink = LocalGlassColors.current.onGlass
        val first = remember { FocusRequester() }
        Text(sheet.title, style = MaterialTheme.typography.headlineSmall, color = ink)
        Text(sheet.summary, style = MaterialTheme.typography.bodyMedium, color = ink.copy(alpha = 0.85f))
        Spacer(Modifier.height(16.dp))
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            sheet.actions.forEachIndexed { index, action ->
                ChoiceLine(
                    name = null,
                    value = action.label,
                    detail = null,
                    onClick = { eventSink(action.onOk) },
                    picked = false,
                    modifier = if (index == 0) Modifier.focusRequester(first) else Modifier,
                )
            }
        }
        SideEffect(Unit) { runCatching { first.requestFocus() } }
    }
}

/** The ages to set by hand, the one set now ticked and focused. */
@Composable
private fun OwnAgeSheet(picker: OwnAgePicker, eventSink: (CommonSenseEvent) -> Unit) {
    GlassSheet(onDismiss = { eventSink(CommonSenseEvent.SheetClosed) }) {
        val focus = remember { FocusRequester() }
        Text(picker.title, style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        val focusAge = picker.selected ?: picker.ages.first()
        LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            items(picker.ages, key = { age -> age }, contentType = { "age" }) { age ->
                ChoiceLine(
                    name = null,
                    value = "$age+",
                    detail = null,
                    onClick = { eventSink(CommonSenseEvent.AgePicked(age)) },
                    picked = age == picker.selected,
                    modifier = if (age == focusAge) Modifier.focusRequester(focus) else Modifier,
                )
            }
        }
        SideEffect(Unit) { runCatching { focus.requestFocus() } }
    }
}
