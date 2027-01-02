import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The colour for text drawn straight on the background: white on a dark one, black on a light one.
/// It fades along with the background.
@Composable
public func onBackgroundColor() -> Color { rememberOnBackgroundColor().value }

/// The same as a state, for a list's cards: call it once and draw their text with
/// `OnBackgroundText`, so the fade only redraws.
@Composable
public func rememberOnBackgroundColor() -> ReadState<Color> {
    animateValueAsState(
        LocalGlassColors.current.onBackground,
        converter: .color,
        animationSpec: .tween(durationMillis: 450),
    )
    .readOnly
}

/// Text straight on the background in `ink`, which is read only while drawing.
@Composable
public func OnBackgroundText(
    _ text: String,
    ink: ReadState<Color>,
    style: TextStyle,
    modifier: Modifier = .empty,
    alpha: Float = 1,
    maxLines: Int = .max,
) {
    BasicText(
        text,
        modifier: modifier,
        style: style,
        overflow: .ellipsis,
        maxLines: maxLines,
        color: { ink.value.copy(alpha: alpha) },
    )
}
