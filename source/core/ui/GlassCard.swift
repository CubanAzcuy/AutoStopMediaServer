import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

public let GlassCardShape = Shape.rounded(28)

/// A glass card with its content in a column. Fields and buttons inside should not blur again, like
/// `HourGlassTextField`.
///
/// `tintAlpha` is how much colour sits over the blur (nil: 0.16 on dark backgrounds, 0.3 on light).
/// `tint` replaces that; for a panel of text over a photo use
/// `LocalGlassColors.current.shade(0.55)`, which keeps white text readable. `contentPadding` nil:
/// 28, 20 in a compact window. With `onClick` the card is a button and lights on focus, hover and
/// press.
@Composable
public func HourGlassCard(
    hazeState: HazeState,
    modifier: Modifier = .empty,
    horizontalAlignment: HAlign = .start,
    spacing: CGFloat = 20,
    contentPadding: CGFloat? = nil,
    tintAlpha: Float? = nil,
    blurRadius: CGFloat = 12,
    borderAlpha: Float = 0.2,
    shape: Shape = GlassCardShape,
    tint: Color? = nil,
    onClick: (() -> Void)? = nil,
    content: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = onClick != nil && isLit(source)
    let colors = LocalGlassColors.current
    let padding = contentPadding ?? (LocalWindowClass.current == .compact ? 20 : 28)
    let lift = animateFloatState(lit ? 1.02 : 1)
    let resting =
        modifier
        .graphicsLayer {
            $0.scaleX = CGFloat(lift.value)
            $0.scaleY = CGFloat(lift.value)
        }
        .clip(shape)
    let clickable =
        onClick.map {
            resting.clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: $0,
            )
        } ?? resting
    Column(
        clickable
            .hourGlass(
                hazeState,
                shape: shape,
                tint: tint ?? colors.tint(tintAlpha ?? (colors.isDark ? 0.16 : 0.3)),
                blurRadius: blurRadius,
                borderAlpha: lit ? 0.5 : borderAlpha,
            )
            .padding(padding),
        spacing: spacing,
        horizontalAlignment: horizontalAlignment,
    ) {
        content()
    }
}
