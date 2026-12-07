package gives.robert.lgtv.feature.gallery.impl

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.feature.gallery.api.ComponentDemo
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.glass.LocalGlassColors

private const val PER_ROW = 4

/** Every component test screen, in the order the gallery lists them. */
enum class Demo(val title: String, val hint: String) {
    TabTray("Tab tray", "LEFT/RIGHT moves the highlight, OK selects. Search is the leftmost tab; BACK closes it."),
    SearchField("Search field", "OK to type. LEFT at the start of the text reaches the mic."),
    TextField("Text fields", "Fields inside a glass card. OK starts typing; the keyboard's action key stops."),
    TopBar("Top bar", "Scaffold + top app bar. Switch title placement and actions; the outline is the content padding."),
    StepDots("Step dots", "Progress through a short flow. Back and Next move the current step."),
    Buttons("Buttons", "Glass buttons and circle buttons. Circle buttons show their label when focused."),
    Icons("Icons", "Every icon drawn in code, at button size and large. OK on Play morphs it to Pause."),
    ToggleGroup("Toggle group", "The tray without search, for any set of tabs. LEFT/RIGHT moves the highlight, OK selects."),
    Panels("Side panels", "Open a panel from either side and cycle its width. BACK closes it."),
    Playback("Playback bar", "Previous, play/pause and next. OK on play/pause morphs the icon."),
    Backdrop("Background image", "Pick a picture (or its colour field) and a glass card or full-screen glass. The slider sets the blur."),
    ServerButtons("Server buttons", "Glass buttons with the Jellyfin and Plex icons. Focusing one recolours the background."),
    Typography("Typography", "Font, size, weight, spacing and line height for each kind of text."),
    DepartureBoard("Departure board", "A loading screen like a Tokyo platform board. Pick the language and where it is heading."),
    Badges("Badges", "Resolution, age rating and HDR badges, drawn in code. Each row is shown small and large."),
    PlaybackChoices("What will play", "The version, audio and subtitles that Play will use. OK on a line opens its options; BACK closes."),
    VhsSpines("VHS spines","Tapes seen from the spine, drawn in code: the title runs down it, with its rating and picture window."),
    ;

    companion object {
        fun fromId(id: String): Demo? = entries.firstOrNull { it.name == id }
    }
}

/** The gallery, opening each demo through [navigator]. */
@Composable
fun ComponentGalleryRoute(navigator: Navigator) {
    ComponentGalleryScreen(onOpen = { demo -> navigator.push(ComponentDemo(demo.name)) })
}

/** Lists the component test screens. [onOpen] opens one. */
@Composable
fun ComponentGalleryScreen(onOpen: (Demo) -> Unit) {
    val requesters = remember { Demo.entries.map { FocusRequester() } }
    // The demo opened last, so BACK lands on it instead of the first button.
    var lastOpened by rememberSaveable { mutableIntStateOf(0) }
    GeometricBackground { hazeState ->
        Scaffold(topBar = { TopAppBar(title = { Text("Components") }) }) { padding ->
            Column(
                modifier = Modifier.fillMaxSize().padding(padding),
                verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    "Test screens for each UI component. BACK returns here.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = LocalGlassColors.current.onGlass.copy(alpha = 0.75f),
                )
                Demo.entries.chunked(PER_ROW).forEach { demos ->
                    Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                        demos.forEach { demo ->
                            GlassButton(
                                label = demo.title,
                                hazeState = hazeState,
                                onClick = {
                                    lastOpened = demo.ordinal
                                    onOpen(demo)
                                },
                                modifier = Modifier.focusRequester(requesters[demo.ordinal]),
                            )
                        }
                    }
                }
            }
        }
    }
    SideEffect(Unit) { runCatching { requesters[lastOpened].requestFocus() } }
}
