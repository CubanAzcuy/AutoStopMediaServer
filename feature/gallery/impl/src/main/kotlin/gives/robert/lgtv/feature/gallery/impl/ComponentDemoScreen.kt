package gives.robert.lgtv.feature.gallery.impl

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.CenterAlignedTopAppBar
import gives.robert.lgtv.ui.GoogleFonts
import gives.robert.lgtv.ui.Scaffold
import gives.robert.lgtv.ui.ScreenHeader
import gives.robert.lgtv.ui.SettingsAction
import gives.robert.lgtv.ui.TopAppBar
import gives.robert.lgtv.ui.TopAppBarDefaults
import gives.robert.lgtv.ui.TvSafeArea
import gives.robert.lgtv.ui.appTypography
import gives.robert.lgtv.ui.glass.BackgroundImage
import gives.robert.lgtv.ui.glass.CircleGlassButton
import gives.robert.lgtv.ui.glass.CircleIcon
import gives.robert.lgtv.ui.glass.ColorFieldBackground
import gives.robert.lgtv.ui.glass.FullScreenGlass
import gives.robert.lgtv.ui.glass.GearIcon
import gives.robert.lgtv.ui.glass.GeometricBackground
import gives.robert.lgtv.ui.glass.GeometricImages
import gives.robert.lgtv.ui.glass.GeometricPalette
import gives.robert.lgtv.ui.glass.GlassButton
import gives.robert.lgtv.ui.glass.GlassSearchField
import gives.robert.lgtv.ui.glass.GlassSlider
import gives.robert.lgtv.ui.glass.GlassStyle
import gives.robert.lgtv.ui.glass.GlassTextField
import gives.robert.lgtv.ui.glass.Glyph
import gives.robert.lgtv.ui.glass.LocalBackgroundSeed
import gives.robert.lgtv.ui.glass.LocalGlassColors
import gives.robert.lgtv.ui.glass.MenuIcon
import gives.robert.lgtv.ui.glass.PanelSide
import gives.robert.lgtv.ui.glass.PanelSize
import gives.robert.lgtv.ui.glass.PlayPauseIcon
import gives.robert.lgtv.ui.glass.PlaybackBar
import gives.robert.lgtv.ui.glass.SidePanel
import gives.robert.lgtv.ui.glass.StepDots
import gives.robert.lgtv.ui.glass.TabTray
import gives.robert.lgtv.ui.glass.Toggle
import gives.robert.lgtv.ui.glass.ToggleGroup
import gives.robert.lgtv.ui.glass.backgroundIsDark
import gives.robert.lgtv.ui.glass.glassPill
import gives.robert.lgtv.ui.glass.hazeGlass
import gives.robert.lgtv.ui.glass.rememberTabTrayState
import gives.robert.lgtv.ui.glass.rememberVoiceInput
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import gives.robert.lgtv.ui.R as UiR

/** One component test screen. */
@Composable
fun ComponentDemoScreen(demo: Demo) {
    // The Backdrop demo swaps the picture itself, so it draws its own Backdrop.
    if (demo == Demo.Backdrop) return BackdropDemo()
    if (demo == Demo.ServerButtons) return ServerButtonsDemo()
    if (demo == Demo.Typography) return TypographyDemo()
    if (demo == Demo.DepartureBoard) return DepartureBoardDemo()
    if (demo == Demo.TopBar) return TopBarDemo()
    GeometricBackground { hazeState ->
        ScreenHeader(demo.title, Modifier.align(Alignment.TopStart), hint = demo.hint)
        when (demo) {
            Demo.TabTray -> TabTrayDemo(hazeState)
            Demo.SearchField -> SearchFieldDemo(hazeState)
            Demo.TextField -> TextFieldDemo(hazeState)
            Demo.Buttons -> ButtonsDemo(hazeState)
            Demo.Icons -> IconsDemo(hazeState)
            Demo.ToggleGroup -> ToggleGroupDemo(hazeState)
            Demo.Panels -> PanelsDemo(hazeState)
            Demo.Playback -> PlaybackDemo(hazeState)
            Demo.Backdrop -> Unit
            Demo.ServerButtons -> Unit
            Demo.Typography -> Unit
            Demo.DepartureBoard -> Unit
            Demo.TopBar -> Unit
            Demo.StepDots -> StepDotsDemo(hazeState)
            Demo.Badges -> BadgesDemo()
            Demo.VhsSpines -> VhsSpinesDemo()
            Demo.PlaybackChoices -> PlaybackChoicesDemo(hazeState)
        }
    }
}

/** A line of read-out text under a demo, showing what the component reported. */
@Composable
private fun Readout(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier = modifier, style = MaterialTheme.typography.bodyLarge, color = LocalGlassColors.current.onGlass)
}

@Composable
private fun BoxScope.TabTrayDemo(hazeState: HazeState) {
    var selected by remember { mutableIntStateOf(0) }
    var lastSearch by remember { mutableStateOf("") }
    val tray = rememberTabTrayState()
    val tabs = (0 until 5).map { Toggle(label = "Tab ${it + 1}", key = it, selected = it == selected) }
    BackHandler(enabled = tray.isSearchActive) { tray.closeSearch() }
    TabTray(
        tabs = tabs,
        onTabSelected = { selected = it.key },
        hazeState = hazeState,
        state = tray,
        onSearch = { lastSearch = it },
        modifier = Modifier.align(Alignment.TopCenter).padding(top = 150.dp),
    )
    Column(modifier = Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
        Readout("Selected: Tab ${selected + 1}")
        Readout("Search open: ${tray.isSearchActive}   query: \"${tray.query}\"")
        Readout("Last submitted: \"$lastSearch\"")
        Row(modifier = Modifier.padding(top = 24.dp), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            GlassButton(label = "Open search", hazeState = hazeState, onClick = { tray.openSearch() })
            GlassButton(label = "Close search", hazeState = hazeState, onClick = { tray.closeSearch() })
        }
    }
}

@Composable
private fun BoxScope.SearchFieldDemo(hazeState: HazeState) {
    var query by remember { mutableStateOf("") }
    var submitted by remember { mutableStateOf("") }
    // Forces the glow on without the microphone, to look at the animation.
    var glowOnly by remember { mutableStateOf(false) }
    val voice = rememberVoiceInput(
        onPartial = { query = it },
        onResult = {
            query = it
            submitted = it
        },
    )
    Column(
        modifier = Modifier.align(Alignment.Center),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(24.dp),
    ) {
        GlassSearchField(
            hazeState = hazeState,
            query = query,
            onQueryChange = { query = it },
            onSubmit = { submitted = it },
            listening = voice.isListening || glowOnly,
            onVoiceClick = { if (voice.isListening) voice.stop() else voice.start() },
        )
        Readout("Query: \"$query\"   submitted: \"$submitted\"   listening: ${voice.isListening}")
        GlassButton(label = "Toggle red glow", hazeState = hazeState, onClick = { glowOnly = !glowOnly })
    }
}

@Composable
private fun BoxScope.ButtonsDemo(hazeState: HazeState) {
    var lastClicked by remember { mutableStateOf("nothing yet") }
    Column(
        modifier = Modifier.align(Alignment.Center),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(32.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            GlassButton(label = "Glass button", hazeState = hazeState, onClick = { lastClicked = "Glass button" })
            GlassButton(label = "Another one", hazeState = hazeState, onClick = { lastClicked = "Another one" })
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
            CircleIcon.entries.forEach { icon ->
                CircleGlassButton(label = icon.name, hazeState = hazeState, onClick = { lastClicked = "Circle ${icon.name}" }) {
                    icon.Glyph()
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
            CircleGlassButton(label = "Label before icon", hazeState = hazeState, labelBeforeIcon = true, onClick = { lastClicked = "Label before" }) {
                GearIcon()
            }
            CircleGlassButton(label = "No animation", hazeState = hazeState, animate = false, onClick = { lastClicked = "No animation" }) {
                MenuIcon()
            }
            CircleGlassButton(label = "", hazeState = hazeState, onClick = { lastClicked = "No label" }) {
                MenuIcon()
            }
        }
        Readout("Last clicked: $lastClicked")
    }
}

@Composable
private fun BoxScope.IconsDemo(hazeState: HazeState) {
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val scheme = LocalGlassColors.current
    var playing by remember { mutableStateOf(false) }
    val morph by animateFloatAsState(if (playing) 1f else 0f, tween(300), label = "IconsDemoMorph")
    Row(modifier = Modifier.align(Alignment.Center), horizontalArrangement = Arrangement.spacedBy(28.dp)) {
        CircleIcon.entries.forEach { icon ->
            var focused by remember { mutableStateOf(false) }
            val shape = RoundedCornerShape(16.dp)
            Column(
                modifier = Modifier
                    .clip(shape)
                    .onFocusChanged { focused = it.isFocused }
                    .clickable { if (icon == CircleIcon.PlayPause) playing = !playing }
                    .glassPill(input, selected = false, focused = focused, shape = shape)
                    .padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                icon.Glyph()
                if (icon == CircleIcon.PlayPause) {
                    PlayPauseIcon(morph = morph, modifier = Modifier.size(56.dp))
                } else {
                    icon.Glyph(modifier = Modifier.size(56.dp))
                }
                Text(icon.name, style = MaterialTheme.typography.labelSmall, color = scheme.onGlass)
            }
        }
    }
}

@Composable
private fun BoxScope.ToggleGroupDemo(hazeState: HazeState) {
    var three by remember { mutableIntStateOf(0) }
    var two by remember { mutableIntStateOf(0) }
    val threeLabels = listOf("Movies", "Shows", "Music")
    val twoLabels = listOf("Grid", "List")
    Column(
        modifier = Modifier.align(Alignment.Center),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(32.dp),
    ) {
        ToggleGroup(
            toggles = threeLabels.mapIndexed { i, label -> Toggle(label, key = i, selected = i == three) },
            hazeState = hazeState,
            onClick = { three = it.key },
        )
        ToggleGroup(
            toggles = twoLabels.mapIndexed { i, label -> Toggle(label, key = i, selected = i == two) },
            hazeState = hazeState,
            onClick = { two = it.key },
        )
        Readout("Selected: ${threeLabels[three]} / ${twoLabels[two]}")
    }
}

@Composable
private fun BoxScope.TextFieldDemo(hazeState: HazeState) {
    var address by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var pin by remember { mutableStateOf("12") }
    var submitted by remember { mutableStateOf("Nothing submitted yet") }
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val glassColors = LocalGlassColors.current
    val dark = backgroundIsDark()

    // The fields sit in a glass card, the way a sign-in panel would use them.
    Column(
        modifier = Modifier
            .align(Alignment.Center)
            .width(520.dp)
            .hazeGlass(
                input = input,
                style = GlassStyle.regular.then {
                    shape(RoundedCornerShape(28.dp))
                    tint(glassColors.tint(if (dark) 0.16f else 0.3f))
                    blurRadius(12.dp)
                    border(1.dp, Color.White.copy(alpha = 0.2f))
                },
            )
            .padding(28.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        GlassTextField(
            value = address,
            onValueChange = { address = it },
            label = "Server address",
            placeholder = "http://192.168.1.20:8096",
            supportingText = "Include the port, e.g. 8096 for Jellyfin",
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Next),
            onImeAction = { submitted = "Address: $address" },
            modifier = Modifier.fillMaxWidth(),
        )
        GlassTextField(
            value = password,
            onValueChange = { password = it },
            label = "Password",
            placeholder = "Password",
            visualTransformation = PasswordVisualTransformation(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
            onImeAction = { submitted = "Password: ${password.length} characters" },
            modifier = Modifier.fillMaxWidth(),
        )
        GlassTextField(
            value = pin,
            onValueChange = { pin = it.filter(Char::isDigit).take(4) },
            label = "PIN",
            errorText = if (pin.length in 1..3) "PINs are 4 digits" else null,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = ImeAction.Done),
            visualTransformation = PasswordVisualTransformation(),
            modifier = Modifier.fillMaxWidth(),
        )
        GlassTextField(
            value = "Can't edit this",
            onValueChange = {},
            label = "Disabled",
            enabled = false,
            modifier = Modifier.fillMaxWidth(),
        )
        Readout(submitted)
    }
}

@Composable
private fun BoxScope.StepDotsDemo(hazeState: HazeState) {
    var step by remember { mutableIntStateOf(0) }
    var count by remember { mutableIntStateOf(3) }
    Column(
        modifier = Modifier.align(Alignment.Center),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(32.dp),
    ) {
        StepDots(count = count, current = step)
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            GlassButton(label = "Back", hazeState = hazeState, onClick = { step = (step - 1).coerceAtLeast(0) })
            GlassButton(label = "Next", hazeState = hazeState, onClick = { step = (step + 1).coerceAtMost(count - 1) })
            GlassButton(
                label = "Steps: $count",
                hazeState = hazeState,
                onClick = {
                    count = if (count >= 6) 2 else count + 1
                    step = step.coerceAtMost(count - 1)
                },
            )
        }
        Readout("Step ${step + 1} of $count")
    }
}

/** The real Scaffold and top bars, full screen, so their spacing can be checked on the TV. */
@Composable
private fun TopBarDemo() {
    var centered by remember { mutableStateOf(true) }
    var showSettings by remember { mutableStateOf(true) }
    var tab by remember { mutableIntStateOf(0) }
    var settingsClicks by remember { mutableIntStateOf(0) }
    val tabs = listOf("Home", "Movies", "Shows", "Music")

    GeometricBackground { hazeState ->
        val actions: @Composable RowScope.() -> Unit = {
            if (showSettings) SettingsAction(hazeState, onClick = { settingsClicks++ })
        }
        Scaffold(
            topBar = {
                if (centered) {
                    CenterAlignedTopAppBar(
                        center = {
                            ToggleGroup(
                                toggles = tabs.mapIndexed { i, label -> Toggle(label, key = i, selected = i == tab) },
                                hazeState = hazeState,
                                onClick = { tab = it.key },
                            )
                        },
                        actions = actions,
                    )
                } else {
                    TopAppBar(title = { Text(Demo.TopBar.title) }, actions = actions)
                }
            },
        ) { padding ->
            // The outline shows exactly the area the Scaffold hands to content.
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding)
                    .border(1.dp, LocalGlassColors.current.onGlass.copy(alpha = 0.35f), RoundedCornerShape(12.dp)),
                contentAlignment = Alignment.Center,
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(20.dp),
                ) {
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        GlassButton(
                            label = if (centered) "Title: centred tabs" else "Title: start text",
                            hazeState = hazeState,
                            onClick = { centered = !centered },
                        )
                        GlassButton(
                            label = if (showSettings) "Settings: on" else "Settings: off",
                            hazeState = hazeState,
                            onClick = { showSettings = !showSettings },
                        )
                    }
                    Readout(
                        "Tab: ${tabs[tab]}  ·  Settings pressed $settingsClicks×  ·  " +
                            "bar ${TvSafeArea.Top.value.toInt()} + ${TopAppBarDefaults.Height.value.toInt()}dp",
                    )
                }
            }
        }
    }
}

@Composable
private fun BoxScope.PanelsDemo(hazeState: HazeState) {
    var leftOpen by remember { mutableStateOf(false) }
    var rightOpen by remember { mutableStateOf(false) }
    var panelSize by remember { mutableStateOf(PanelSize.Medium) }
    BackHandler(enabled = leftOpen || rightOpen) {
        leftOpen = false
        rightOpen = false
    }
    Row(
        modifier = Modifier.align(Alignment.Center),
        horizontalArrangement = Arrangement.spacedBy(24.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        GlassButton(label = "Left panel", hazeState = hazeState, onClick = { leftOpen = !leftOpen })
        GlassButton(
            label = "Width: ${panelSize.name}",
            hazeState = hazeState,
            onClick = { panelSize = PanelSize.entries[(panelSize.ordinal + 1) % PanelSize.entries.size] },
        )
        GlassButton(label = "Right panel", hazeState = hazeState, onClick = { rightOpen = !rightOpen })
    }
    SidePanel(
        visible = leftOpen,
        side = PanelSide.Start,
        size = panelSize,
        hazeState = hazeState,
        modifier = Modifier.align(Alignment.CenterStart),
    ) { PanelOptions() }
    SidePanel(
        visible = rightOpen,
        side = PanelSide.End,
        size = panelSize,
        hazeState = hazeState,
        modifier = Modifier.align(Alignment.CenterEnd),
    ) { PanelOptions() }
}

@Composable
private fun PanelOptions() {
    val scheme = LocalGlassColors.current
    listOf("Option A", "Option B", "Option C").forEach {
        Text(it, style = MaterialTheme.typography.titleMedium, color = scheme.onGlass)
    }
}

@Composable
private fun BoxScope.PlaybackDemo(hazeState: HazeState) {
    var isPlaying by remember { mutableStateOf(false) }
    var lastAction by remember { mutableStateOf("nothing yet") }
    Readout("Last action: $lastAction   playing: $isPlaying", modifier = Modifier.align(Alignment.Center))
    Box(modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 40.dp)) {
        PlaybackBar(
            hazeState = hazeState,
            onPrevious = { lastAction = "Previous" },
            onPlayPause = {
                isPlaying = !isPlaying
                lastAction = if (isPlaying) "Play" else "Pause"
            },
            onNext = { lastAction = "Next" },
            isPlaying = isPlaying,
        )
    }
}

/**
 * BackgroundImage with a stand-in for a server image: made-up colour posters (ColorPosters) go
 * through exactly the path a downloaded movie or show image will take.
 */
@Composable
private fun BackdropDemo() {
    val posters = remember { listOf(1, 4, 8).map { seed -> ColorPosters.make(seed) } }
    val sources = listOf("Generated", "Poster 1", "Poster 2", "Poster 3")
    val modes = listOf("Picture", "Colour field")
    val glassSizes = listOf("Glass card", "Full-screen glass")
    var source by remember { mutableIntStateOf(1) }
    var mode by remember { mutableIntStateOf(0) }
    var fullScreen by remember { mutableIntStateOf(0) }
    var blur by remember { mutableFloatStateOf(12f) }
    val seed = LocalBackgroundSeed.current
    val image: ImageBitmap = if (source == 0) {
        remember(seed) { GeometricImages.get(seed) }
    } else {
        posters[source - 1]
    }
    val body: @Composable BoxScope.(HazeState) -> Unit = { hazeState ->
        val glassColors = LocalGlassColors.current
        val glassInput = remember(hazeState) { HazeInput.Sources(hazeState) }
        // The controls take the HazeState of whatever they sit on: the picture, or the full-screen glass layer.
        val controls: @Composable BoxScope.(HazeState) -> Unit = { hazeState ->
            val glassInput = remember(hazeState) { HazeInput.Sources(hazeState) }
            ScreenHeader(Demo.Backdrop.title, Modifier.align(Alignment.TopStart), hint = Demo.Backdrop.hint)
            Column(
                modifier = Modifier.align(Alignment.Center).padding(top = 120.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                ToggleGroup(
                    toggles = sources.mapIndexed { i, label -> Toggle(label, key = i, selected = i == source) },
                    hazeState = hazeState,
                    onClick = { source = it.key },
                )
                ToggleGroup(
                    toggles = modes.mapIndexed { i, label -> Toggle(label, key = i, selected = i == mode) },
                    hazeState = hazeState,
                    onClick = { mode = it.key },
                )
                ToggleGroup(
                    toggles = glassSizes.mapIndexed { i, label -> Toggle(label, key = i, selected = i == fullScreen) },
                    hazeState = hazeState,
                    onClick = { fullScreen = it.key },
                )
                Row(horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) {
                    GlassSlider(value = blur, onValueChange = { blur = it }, range = 0f..40f, step = 1f, hazeState = hazeState)
                    Readout("Glass blur ${blur.toInt()}dp")
                }
                // Glass card: a big card whose blurRadius is the slider (with full-screen glass, it's plain).
                val cardShape = RoundedCornerShape(24.dp)
                Box(
                    Modifier
                        .then(
                            if (fullScreen == 1) Modifier else Modifier.hazeGlass(
                                input = glassInput,
                                style = GlassStyle.regular.then {
                                    shape(cardShape)
                                    tint(glassColors.tint(0.14f))
                                    blurRadius(blur.dp)
                                    border(1.dp, Color.White.copy(alpha = 0.3f))
                                },
                            ),
                        )
                        .padding(28.dp),
                ) { ColorSwatches() }
            }
        }
        // Full-screen glass: one glass layer over the whole background, blurred by the slider.
        // The controls sit on it, so their glass frosts the blurred layer (on every Android version).
        if (fullScreen == 1) {
            FullScreenGlass(glassInput, blurRadius = blur.dp, tint = glassColors.tint(0.10f), content = controls)
        } else {
            controls(hazeState)
        }
    }
    // Picture: the image itself. Colour field: only its 5x5 colours, stretched smooth.
    if (mode == 0) BackgroundImage(image, content = body) else ColorFieldBackground(image, content = body)
}

/** What sampleColors() found: the average colour, the 5x5 grid, and whether it counts as dark. */
@Composable
private fun ColorSwatches() {
    val colors = LocalGlassColors.current
    Row(horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(72.dp).clip(RoundedCornerShape(12.dp)).background(colors.average))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            (0 until 5).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    (0 until 5).forEach { col ->
                        Box(Modifier.size(13.dp).background(Color(colors.grid[row * 5 + col])))
                    }
                }
            }
        }
        Readout("average  ·  5×5 grid  ·  ${if (colors.isDark) "dark → light glass" else "light → dark glass"}")
    }
}

/**
 * The Jellyfin and Plex icons on glass buttons. Focus picks the background palette:
 * Jellyfin → the default purple, Plex → grey-to-black with Plex's yellow and orange.
 */
@Composable
private fun ServerButtonsDemo() {
    var palette by remember { mutableStateOf(GeometricPalette.Purple) }
    val seed = LocalBackgroundSeed.current
    // Draw the Plex palette ahead of time, off the main thread, so the first swap is instant.
    LaunchedEffect(seed) {
        withContext(Dispatchers.Default) { GeometricImages.get(seed, GeometricPalette.Plex) }
    }
    GeometricBackground(palette = palette) { hazeState ->
        ScreenHeader(Demo.ServerButtons.title, Modifier.align(Alignment.TopStart), hint = Demo.ServerButtons.hint)
        // Same width, content on the left: the icons line up in a column.
        Column(modifier = Modifier.align(Alignment.Center), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            GlassButton(
                label = "Jellyfin",
                hazeState = hazeState,
                onClick = {},
                modifier = Modifier.width(220.dp).onFocusChanged { if (it.isFocused) palette = GeometricPalette.Purple },
                contentAlignment = Alignment.CenterStart,
                iconSpacing = 16.dp,
            ) {
                Image(painterResource(UiR.drawable.ic_jellyfin), contentDescription = null, modifier = Modifier.size(28.dp))
            }
            GlassButton(
                label = "Plex",
                hazeState = hazeState,
                onClick = {},
                modifier = Modifier.width(220.dp).onFocusChanged { if (it.isFocused) palette = GeometricPalette.Plex },
                contentAlignment = Alignment.CenterStart,
                iconSpacing = 16.dp,
            ) {
                Image(painterResource(UiR.drawable.ic_plex), contentDescription = null, modifier = Modifier.size(28.dp))
            }
        }
    }
}
