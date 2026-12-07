package gives.robert.lgtv.ui.glass

import android.os.Build
import android.view.WindowManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider

/**
 * A side sheet in its own window (a dialog), sliding in from [side]: options to pick from, the
 * full text of something, details. Show it with `if (open)`; it's gone when [onDismiss] runs.
 *
 * Being its own window does the fiddly parts: the D-pad can't move focus out of it, BACK calls
 * [onDismiss], and when it closes, focus goes back to whatever had it before (the button that
 * opened it). Callbacks inside work as anywhere else.
 *
 * Focus starts nowhere in a new window: give the first item a FocusRequester and request it in a
 * LaunchedEffect. The screen behind is blurred where the system can (Android 12+) and dimmed.
 */
@Composable
fun GlassSheet(
    onDismiss: () -> Unit,
    side: PanelSide = PanelSide.End,
    size: PanelSize = PanelSize.Large,
    content: @Composable ColumnScope.() -> Unit,
) {
    // Read here: the dialog's content shares the screen's composition locals, but this keeps the
    // sheet's colour from the screen it's opened over.
    val shade = LocalGlassColors.current.shade(0.75f)
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        BlurBehind()
        val fromStart = side == PanelSide.Start
        Box(Modifier.fillMaxSize(), contentAlignment = if (fromStart) Alignment.CenterStart else Alignment.CenterEnd) {
            SlideIn(fromStart) {
                SheetColumn(fromStart, size, shade, content)
            }
        }
    }
}

/** The sheet itself: full height, [size] wide, rounded on the inside edge, dark glass. */
@Composable
private fun SheetColumn(fromStart: Boolean, size: PanelSize, shade: Color, content: @Composable ColumnScope.() -> Unit) {
    val shape = if (fromStart) RoundedCornerShape(topEnd = 28.dp, bottomEnd = 28.dp) else RoundedCornerShape(topStart = 28.dp, bottomStart = 28.dp)
    Column(
        Modifier
            .fillMaxHeight()
            .padding(vertical = 8.dp)
            .width(size.width)
            .clip(shape)
            .background(shade)
            .border(1.dp, Color.White.copy(alpha = 0.2f), shape)
            .padding(24.dp),
        content = content,
    )
}

/** Slides [content] in from its edge once, when the sheet opens. */
@Composable
private fun SlideIn(fromStart: Boolean, content: @Composable () -> Unit) {
    val shown = remember { MutableTransitionState(false).apply { targetState = true } }
    AnimatedVisibility(shown, enter = slideInHorizontally { if (fromStart) -it else it } + fadeIn()) { content() }
}

/** Dims the screen behind the dialog, and blurs it on Android 12+ (the window does it, cheaply). */
@Composable
private fun BlurBehind() {
    val view = LocalView.current
    // Once per dialog window: a keyed SideEffect (nothing to undo, the window goes with the dialog).
    SideEffect(view) {
        (view.parent as? DialogWindowProvider)?.window?.let { window ->
            window.setDimAmount(0.35f)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                window.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
                window.attributes = window.attributes.apply { blurBehindRadius = 48 }
            }
        }
    }
}
