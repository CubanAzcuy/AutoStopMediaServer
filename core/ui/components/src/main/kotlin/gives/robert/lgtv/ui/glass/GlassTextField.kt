package gives.robert.lgtv.ui.glass

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.tv.material3.MaterialTheme
import androidx.tv.material3.Text
import gives.robert.lgtv.ui.requestWhenReady

/**
 * A text field for use inside a glass container (a panel, card or side panel). It doesn't blur
 * again: it's a slightly lighter inset with square-ish corners, like an iOS grouped field or a
 * Material filled field, with the [label] above and the [supportingText] (or error) below.
 *
 * ```
 * GlassTextField(
 *     value = state.address,
 *     onValueChange = { eventSink(Event.AddressChanged(it)) },
 *     label = "Server address",
 *     placeholder = "http://192.168.1.20:8096",
 *     keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go),
 *     onImeAction = { eventSink(Event.ConnectClicked) },
 * )
 * ```
 *
 * D-pad: the field is a focus stop like a button; it doesn't pop the keyboard just by being
 * passed over. OK starts typing and shows the keyboard. The keyboard's action key (Done/Go/…)
 * stops typing, returns focus to the field and calls [onImeAction]. While typing with the
 * keyboard closed (Back), OK reopens it and Up/Down move on to the next control.
 */
@Composable
fun GlassTextField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    label: String? = null,
    placeholder: String? = null,
    /** Help under the field. Replaced by [errorText] when that is set. */
    supportingText: String? = null,
    /** Set to show the field in its error state, with this message under it. */
    errorText: String? = null,
    enabled: Boolean = true,
    leadingIcon: (@Composable () -> Unit)? = null,
    trailingIcon: (@Composable () -> Unit)? = null,
    /** e.g. PasswordVisualTransformation() for passwords and PINs. */
    visualTransformation: VisualTransformation = VisualTransformation.None,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    /** The keyboard's action key was pressed (after typing stops). */
    onImeAction: () -> Unit = {},
    height: Dp = GlassTextFieldDefaults.Height,
) {
    val colors = LocalGlassColors.current
    val isError = errorText != null
    val outer = remember { FocusRequester() }
    val inner = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    var focused by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf(false) }
    // The keyboard's action key: focus goes back to the field once it can take it again.
    var returnFocus by remember { mutableStateOf(false) }

    val focusManager = LocalFocusManager.current

    // OK on the field: move focus into the text, then show the keyboard. Focusing alone doesn't
    // open it, and show() is ignored until the field has focus and its input session has started,
    // so wait a frame first.
    LaunchedEffect(editing) {
        if (editing) {
            runCatching { inner.requestFocus() }
            withFrameNanos { }
            keyboard?.show()
        } else if (returnFocus) {
            // Only now: while editing, the field's own focus target is off, so asking at once failed.
            outer.requestWhenReady()
            returnFocus = false
        }
    }

    val active = focused || editing
    // Fill and border are kept as State and read only while drawing (see drawWithCache below), so a
    // focus change animates them without recomposing the field on every frame.
    val fill = animateColorAsState(
        colors.onGlass.copy(alpha = if (editing) 0.16f else if (focused) 0.12f else 0.06f),
        tween(150), label = "GlassTextFieldFill",
    )
    val borderColor = animateColorAsState(
        when {
            isError -> GlassTextFieldDefaults.ErrorColor
            active -> colors.onGlass.copy(alpha = 0.9f)
            else -> colors.onGlass.copy(alpha = 0.18f)
        },
        tween(150), label = "GlassTextFieldBorder",
    )
    val borderWidth = animateDpAsState(if (active || isError) 2.dp else 1.dp, tween(150), label = "GlassTextFieldBorderWidth")
    val lift by animateFloatAsState(if (focused && !editing) 1.02f else 1f, label = "GlassTextFieldLift")
    val shape = GlassTextFieldDefaults.Shape

    Column(
        modifier = modifier.graphicsLayer { alpha = if (enabled) 1f else 0.5f },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (label != null) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                color = if (isError) GlassTextFieldDefaults.ErrorColor else colors.onGlass.copy(alpha = 0.75f),
                modifier = Modifier.padding(start = 4.dp),
            )
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(height)
                .graphicsLayer {
                    scaleX = lift
                    scaleY = lift
                }
                .clip(shape)
                // Fill behind, border on top, like background + border, but read while drawing. The
                // outline is rebuilt only when the size or the border width changes.
                .drawWithCache {
                    val stroke = borderWidth.value.toPx()
                    val outline = shape.createOutline(Size(size.width - stroke, size.height - stroke), layoutDirection, this)
                    onDrawWithContent {
                        drawRect(fill.value)
                        drawContent()
                        translate(stroke / 2, stroke / 2) { drawOutline(outline, borderColor.value, style = Stroke(stroke)) }
                    }
                }
                // The focus stop the D-pad lands on. OK on it starts typing.
                .focusRequester(outer)
                .onFocusChanged { focused = it.isFocused }
                .focusProperties { canFocus = enabled }
                .clickable(enabled = enabled && !editing) { editing = true }
                .padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            leadingIcon?.invoke()
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                val textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.onGlass)
                if (value.isEmpty() && placeholder != null) {
                    Text(
                        text = placeholder,
                        style = textStyle,
                        color = colors.onGlass.copy(alpha = 0.4f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                BasicTextField(
                    value = value,
                    onValueChange = onValueChange,
                    enabled = enabled,
                    singleLine = true,
                    textStyle = textStyle,
                    cursorBrush = SolidColor(colors.onGlass),
                    visualTransformation = visualTransformation,
                    keyboardOptions = keyboardOptions,
                    keyboardActions = KeyboardActions(onAny = {
                        returnFocus = true
                        editing = false
                        keyboard?.hide()
                        onImeAction()
                    }),
                    modifier = Modifier
                        .fillMaxWidth()
                        // Only focusable while typing, so passing over the field never pops the keyboard.
                        .focusProperties { canFocus = editing }
                        .focusRequester(inner)
                        .onFocusChanged { if (!it.isFocused && editing) editing = false }
                        .onPreviewKeyEvent { event ->
                            if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                            when (event.key) {
                                // Keyboard closed with Back but still typing: OK brings it back.
                                Key.DirectionCenter, Key.Enter -> {
                                    keyboard?.show()
                                    true
                                }
                                // Up/Down stop typing and move on, like leaving any other control.
                                Key.DirectionUp, Key.DirectionDown -> {
                                    editing = false
                                    keyboard?.hide()
                                    focusManager.moveFocus(
                                        if (event.key == Key.DirectionUp) FocusDirection.Up else FocusDirection.Down,
                                    )
                                    true
                                }
                                else -> false
                            }
                        },
                )
            }
            trailingIcon?.invoke()
        }

        val below = errorText ?: supportingText
        if (below != null) {
            Text(
                text = below,
                style = MaterialTheme.typography.bodySmall,
                color = if (isError) GlassTextFieldDefaults.ErrorColor else colors.onGlass.copy(alpha = 0.6f),
                modifier = Modifier.padding(start = 4.dp),
            )
        }
    }
}

object GlassTextFieldDefaults {
    /** Square-ish corners: rounder than Material's 4dp, flatter than the pill buttons. */
    val Shape = RoundedCornerShape(12.dp)
    val Height: Dp = 48.dp
    val ErrorColor = Color(0xFFFF6B6B)
}
