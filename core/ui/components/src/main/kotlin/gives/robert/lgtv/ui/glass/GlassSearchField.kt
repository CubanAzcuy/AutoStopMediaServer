package gives.robert.lgtv.ui.glass


import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.isSpecified
import androidx.compose.ui.unit.sp
import androidx.tv.material3.MaterialTheme
import dev.chrisbanes.haze.HazeInput
import dev.chrisbanes.haze.HazeState
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/**
 * A glass search control. Collapsed it is a search icon. Pressed, it widens into a text field
 * with a mic button on its left. Focus leaving the whole control while the text is empty collapses it.
 *
 * D-pad: LEFT at the start of the text moves to the mic; RIGHT from the mic returns to the text.
 */
@Composable
fun GlassSearchField(
    hazeState: HazeState,
    query: String,
    onQueryChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    onVoiceClick: () -> Unit = {},
    onSubmit: (String) -> Unit = {},
    /** Starts open, for when search is shown in place of the tray. */
    startExpanded: Boolean = false,
    /** Called when the field collapses (focus left while empty). */
    onClose: () -> Unit = {},
    /** Voice input is listening: the field glows red and the mic pulses. */
    listening: Boolean = false,
    /** Width when open. [Dp.Unspecified] fills the width it's given (the tray uses this to match its own size). */
    expandedWidth: Dp = DefaultExpandedWidth,
    /** Height, open or closed. [Dp.Unspecified] fills the height it's given. Corners are fully round at any height. */
    height: Dp = DefaultHeight,
) {
    var expanded by remember { mutableStateOf(startExpanded) }
    // Collapse only after the control has had focus and then lost it, not on the swap-in.
    var hadFocus by remember { mutableStateOf(false) }
    var groupHasFocus by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val textRequester = remember { FocusRequester() }
    val micRequester = remember { FocusRequester() }
    val input = remember(hazeState) { HazeInput.Sources(hazeState) }
    val dark = backgroundIsDark()
    val glassColors = LocalGlassColors.current
    val scheme = LocalGlassColors.current
    // 0 = closed (a circle), 1 = open. Read only while measuring (see .layout below), so opening and
    // closing doesn't recompose.
    val open = animateFloatAsState(
        targetValue = if (expanded) 1f else 0f,
        animationSpec = tween(260),
        label = "GlassSearchWidth",
    )
    // Fully round ends at any height, including a height that comes from the constraints.
    val shape = RoundedCornerShape(50)

    // Text plus cursor, so LEFT can tell when the cursor is at the start. Outside changes (voice) replace
    // what's shown without writing state during composition: [shown] is derived, typing writes [edited].
    var edited by remember { mutableStateOf(TextFieldValue(query, TextRange(query.length))) }
    val field = if (edited.text == query) edited else TextFieldValue(query, TextRange(query.length))

    // On a TV the on-screen keyboard takes over the D-pad while it is up. So opening search focuses the
    // field without typing; OK on the field starts typing (and shows the keyboard). LEFT reaches the mic.
    var editing by remember { mutableStateOf(false) }
    val keyboard = LocalSoftwareKeyboardController.current
    val editRequester = remember { FocusRequester() }
    // Synchronous, so SideEffect: runs once per change of the key, with no coroutine.
    SideEffect(expanded) {
        if (expanded) runCatching { textRequester.requestFocus() }
    }
    SideEffect(editing) {
        if (editing) runCatching { editRequester.requestFocus() }
    }

    // Listening glow: a soft red bloom that breathes around the field, fading in and out with [listening].
    // Both are kept as State and read only while drawing, so the pulse never recomposes the field.
    val glowIn = animateFloatAsState(if (listening) 1f else 0f, tween(300), label = "VoiceGlowIn")
    // Recomposes only when the glow starts or ends, not on every frame of its fade.
    val glowing by remember { derivedStateOf { glowIn.value > 0f } }
    // The pulse only exists while there's something to pulse: an infinite animation that's read
    // while drawing redraws the field every frame, however faint the glow.
    val pulse = if (listening || glowing) rememberPulse() else StillPulse
    Box(modifier = modifier) {
    if (glowing) {
        Box(
            Modifier
                .matchParentSize()
                .drawBehind {
                    val radius = size.height / 2f
                    // Stacked translucent rounded rects, each a little larger and fainter: a cheap glow.
                    val layers = 10
                    val pulseNow = pulse.value
                    val spread = 3.dp.toPx() * pulseNow
                    val alpha = 0.07f * glowIn.value * pulseNow
                    for (layer in layers downTo 1) {
                        val grow = layer * spread
                        drawRoundRect(
                            color = VoiceRed.copy(alpha = alpha),
                            topLeft = Offset(-grow, -grow),
                            size = Size(size.width + grow * 2, size.height + grow * 2),
                            cornerRadius = CornerRadius(radius + grow),
                        )
                    }
                },
        )
    }
    Row(
        modifier = Modifier
            // Size worked out while measuring: closed is a circle as wide as it is tall, open is
            // [expandedWidth] (or all the width it's given). The animation skips composition.
            .layout { measurable, constraints ->
                val fieldHeight = when {
                    height.isSpecified -> constraints.constrainHeight(height.roundToPx())
                    constraints.hasBoundedHeight -> constraints.maxHeight
                    else -> constraints.constrainHeight(DefaultHeight.roundToPx())
                }
                val full = when {
                    expandedWidth.isSpecified -> expandedWidth.roundToPx()
                    constraints.hasBoundedWidth -> constraints.maxWidth
                    else -> DefaultExpandedWidth.roundToPx()
                }
                val fieldWidth = constraints.constrainWidth((fieldHeight + (full - fieldHeight) * open.value).roundToInt())
                val placeable = measurable.measure(Constraints.fixed(fieldWidth, fieldHeight))
                layout(fieldWidth, fieldHeight) { placeable.place(0, 0) }
            }
            .clip(shape)
            .hazeGlass(
                input = input,
                style = GlassStyle.regular.then {
                    shape(shape)
                    tint(glassColors.tint(if (dark) 0.2f else 0.3f))
                    blurRadius(6.dp)
                    border(1.dp, Color.White.copy(alpha = 0.3f))
                },
            )
            // The listening edge: drawn (not a border modifier) so the pulse is read while drawing only.
            .drawWithCache {
                val stroke = 1.5.dp.toPx()
                val outline = shape.createOutline(Size(size.width - stroke, size.height - stroke), layoutDirection, this)
                onDrawWithContent {
                    drawContent()
                    val alpha = glowIn.value * pulse.value
                    if (alpha > 0f) {
                        translate(stroke / 2, stroke / 2) { drawOutline(outline, VoiceRed.copy(alpha = alpha), style = Stroke(stroke)) }
                    }
                }
            }
            .focusGroup()
            // Collapse when focus leaves the whole control (moving between mic and text does not count).
            .onFocusChanged { state ->
                groupHasFocus = state.hasFocus
                if (state.hasFocus) {
                    hadFocus = true
                } else if (hadFocus && expanded) {
                    // Moving between the mic and the field passes through a brief "no focus" state.
                    // Wait a frame and only collapse if focus really left the control.
                    scope.launch {
                        withFrameNanos { }
                        if (!groupHasFocus && expanded && query.isEmpty()) {
                            expanded = false
                            onClose()
                        }
                    }
                }
            }
            .clickable(enabled = !expanded) { expanded = true }
            .padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Start,
    ) {
        // Voice sits on the left, before the search icon and the text.
        AnimatedVisibility(
            visible = expanded,
            enter = expandHorizontally(tween(260)) + fadeIn(tween(200)),
            exit = shrinkHorizontally(tween(200)) + fadeOut(tween(120)),
        ) {
            var micFocused by remember { mutableStateOf(false) }
            Box(
                modifier = Modifier
                    .padding(end = 4.dp)
                    .size(30.dp)
                    .clip(CircleShape)
                    .focusRequester(micRequester)
                    .onFocusChanged { micFocused = it.isFocused }
                    .clickable(onClick = onVoiceClick)
                    // Pulse read while drawing, so the mic doesn't recompose every frame while listening.
                    .drawBehind {
                        when {
                            listening -> drawRect(VoiceRed.copy(alpha = 0.55f + 0.35f * pulse.value))
                            micFocused -> drawRect(Color.White.copy(alpha = 0.3f))
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                MicIcon()
            }
        }
        SearchIcon(Modifier.padding(start = 4.dp))
        AnimatedVisibility(
            visible = expanded,
            enter = expandHorizontally(tween(260)) + fadeIn(tween(200)),
            exit = shrinkHorizontally(tween(200)) + fadeOut(tween(120)),
        ) {
            var fieldFocused by remember { mutableStateOf(false) }
            // The field "button": the focus stop the D-pad lands on. OK on it starts typing.
            Box(
                modifier = Modifier
                    .padding(start = 4.dp)
                    .width(380.dp)
                    .height(30.dp)
                    .clip(RoundedCornerShape(15.dp))
                    .focusRequester(textRequester)
                    .onFocusChanged { fieldFocused = it.isFocused }
                    .clickable { editing = true }
                    .background(if (fieldFocused) Color.White.copy(alpha = 0.18f) else Color.Transparent)
                    .padding(horizontal = 8.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
            BasicTextField(
                value = field,
                onValueChange = {
                    edited = it
                    if (it.text != query) onQueryChange(it.text)
                },
                singleLine = true,
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = scheme.onGlass, fontSize = 14.sp),
                cursorBrush = SolidColor(scheme.onGlass),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                // Any confirm key submits (Gboard for TV sends Done or Go as often as Search), with
                // the field's own text so the last letter typed is never missed. Then typing ends:
                // the keyboard goes (a handler replaces its own closing, so it stayed up over the
                // results) and focus is back on the field, where DOWN reaches the results.
                keyboardActions = KeyboardActions(onAny = {
                    onSubmit(edited.text)
                    keyboard?.hide()
                    editing = false
                    runCatching { textRequester.requestFocus() }
                }),
                modifier = Modifier
                    .fillMaxWidth()
                    // Only focusable while typing, so the D-pad never lands in it (and pops the keyboard) by accident.
                    .focusProperties { canFocus = editing }
                    .focusRequester(editRequester)
                    .onFocusChanged { if (!it.isFocused && editing) editing = false }
                    // While typing with the keyboard hidden, LEFT at the start of the text goes to the mic.
                    .onPreviewKeyEvent { event ->
                        if (event.type == KeyEventType.KeyDown && event.key == Key.DirectionLeft &&
                            field.selection.collapsed && field.selection.start == 0
                        ) {
                            runCatching { micRequester.requestFocus() }.isSuccess
                        } else {
                            false
                        }
                    },
            )
            }
        }
    }
    }
}

/** The glow's breathing, 0.6 to 1 and back. */
@Composable
private fun rememberPulse(): State<Float> = rememberInfiniteTransition(label = "VoicePulse").animateFloat(
    initialValue = 0.6f,
    targetValue = 1f,
    animationSpec = infiniteRepeatable(tween(700, easing = FastOutSlowInEasing), RepeatMode.Reverse),
    label = "VoicePulseValue",
)

private val StillPulse: State<Float> = mutableFloatStateOf(1f)
private val VoiceRed = Color(0xFFFF3B47)
private val DefaultExpandedWidth = 480.dp
private val DefaultHeight = 40.dp
