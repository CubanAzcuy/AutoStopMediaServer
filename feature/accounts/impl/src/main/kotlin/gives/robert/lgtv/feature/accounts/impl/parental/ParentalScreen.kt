package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.tv.material3.Button
import androidx.tv.material3.ClickableSurfaceDefaults
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Surface
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.ScreenHeader
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.glass.GlassSheet
import gives.robert.lgtv.ui.glass.GlassTextField
import gives.robert.lgtv.ui.glass.LinkCodeSheet
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.PinSheet
import gives.robert.lgtv.ui.glass.palette
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.ui.playback.ChoiceLine
import gives.robert.lgtv.ui.requestWhenReady
import gives.robert.lgtv.ui.showItem

private val LineWidth = 520.dp

/** Presentational only: the PIN and sub-account lines, and the sheet for the step showing. */
@Composable
fun ParentalScreen(screen: Screen<ParentalState, ParentalEvent>) {
    val state = screen.state
    BackHandler { screen.eventSink(ParentalEvent.BackPressed) }
    GeometricBackground(palette = ServerKind.JELLYFIN.palette()) { hazeState ->
        Scaffold(topBar = { TopAppBar() }) { padding ->
            Box(Modifier.fillMaxSize().padding(padding)) {
                if (!state.loading) ParentalLines(state, screen.eventSink, hazeState)
            }
        }
    }
    state.pinPrompt?.let { prompt -> PinSheet(prompt.title, prompt.message, onEntered = { pin -> screen.eventSink(ParentalEvent.PinEntered(pin)) }, onDismiss = { screen.eventSink(ParentalEvent.Cancelled) }) }
    state.newName?.let { name -> NameSheet(name, screen.eventSink) }
    state.picker?.let { picker -> OptionSheet(picker, screen.eventSink) }
    state.traktPanel?.let { panel ->
        LinkCodeSheet(
            panel.title,
            panel.message,
            panel.code,
            panel.url,
            actionLabel = if (panel.failed) "Try again" else "Cancel",
            onAction = { screen.eventSink(ParentalEvent.TraktPanelAnswered(retry = panel.failed)) },
            onClose = { screen.eventSink(ParentalEvent.TraktPanelAnswered(retry = false)) },
        )
    }
}

@Composable
private fun ParentalLines(state: ParentalState, eventSink: (ParentalEvent) -> Unit, hazeState: HazeState) {
    val first = remember { FocusRequester() }
    SideEffect(Unit) { runCatching { first.requestFocus() } }
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(title = "Parental controls", hint = state.notice ?: "For ${state.userName}. Forgot the PIN? Remove the server and add it again.")
        GlassCard(hazeState = hazeState, modifier = Modifier.padding(start = 96.dp, top = 24.dp).width(LineWidth + 56.dp), spacing = 10.dp) {
            state.lines.forEachIndexed { index, line ->
                Surface(
                    onClick = { eventSink(line.onOk) },
                    modifier = Modifier.width(LineWidth).then(if (index == 0) Modifier.focusRequester(first) else Modifier),
                    shape = ClickableSurfaceDefaults.shape(RoundedCornerShape(16.dp)),
                    scale = ClickableSurfaceDefaults.scale(focusedScale = 1.03f),
                    colors = ClickableSurfaceDefaults.colors(
                        containerColor = Color.White.copy(alpha = 0.08f),
                        contentColor = Color.White,
                        focusedContainerColor = Color.White,
                        focusedContentColor = Color.Black,
                    ),
                ) {
                    Column(Modifier.padding(horizontal = 18.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(line.label, style = MaterialTheme.typography.titleMedium)
                        line.detail?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
                    }
                }
            }
        }
    }
}

/** The new sub account's name, then Next (its PIN). */
@Composable
private fun NameSheet(name: String, eventSink: (ParentalEvent) -> Unit) {
    GlassSheet(onDismiss = { eventSink(ParentalEvent.Cancelled) }) {
        val field = remember { FocusRequester() }
        Text("Sub account's name", style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        GlassTextField(
            value = name,
            onValueChange = { typed -> eventSink(ParentalEvent.NameChanged(typed)) },
            label = "Name",
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Text, imeAction = ImeAction.Next),
            onImeAction = { eventSink(ParentalEvent.NameDone) },
            modifier = Modifier.fillMaxWidth().focusRequester(field),
        )
        Spacer(Modifier.height(12.dp))
        Button(onClick = { eventSink(ParentalEvent.NameDone) }) { Text("Next") }
        SideEffect(Unit) { runCatching { field.requestFocus() } }
    }
}

/** The options to pick from, the current one (if any) ticked and focused. */
@Composable
private fun OptionSheet(picker: OptionPicker, eventSink: (ParentalEvent) -> Unit) {
    GlassSheet(onDismiss = { eventSink(ParentalEvent.Cancelled) }) {
        val focus = remember { FocusRequester() }
        Text(picker.title, style = MaterialTheme.typography.headlineSmall, color = LocalGlassColors.current.onGlass)
        Spacer(Modifier.height(16.dp))
        val focusIndex = picker.selected ?: 0
        val listState = rememberLazyListState()
        LazyColumn(state = listState, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            itemsIndexed(picker.options, key = { index, _ -> index }, contentType = { _, _ -> "option" }) { index, option ->
                ChoiceLine(
                    name = null,
                    value = option.label,
                    detail = option.detail,
                    onClick = { eventSink(ParentalEvent.OptionPicked(index)) },
                    picked = index == picker.selected,
                    modifier = if (index == focusIndex) Modifier.focusRequester(focus) else Modifier,
                )
            }
        }
        // For each list of choices: the current one may be further down than the sheet shows.
        LaunchedEffect(picker.title, picker.options.size) {
            listState.showItem(focusIndex)
            focus.requestWhenReady()
        }
    }
}
