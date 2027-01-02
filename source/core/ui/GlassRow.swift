import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let white = Color(0xFFFF_FFFF)
private let black = Color(0xFF00_0000)

/// A row or key to pick, inside a glass card or sheet (it doesn't blur again): faint at rest, white
/// with black ink when focused, hovered or pressed. `content` gets the ink to draw with. At least
/// `minHeight` high. `cornerRadius`, `restingAlpha` (how much ink fills it at rest), `liftedScale`
/// and the paddings are for a key that isn't a row.
@Composable
public func HourGlassRow(
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    minHeight: CGFloat = 48,
    enabled: Bool = true,
    contentAlignment: Alignment = .centerStart,
    cornerRadius: CGFloat = 16,
    restingAlpha: Float = 0.08,
    liftedScale: Float = 1.02,
    horizontalPadding: CGFloat = 18,
    verticalPadding: CGFloat = 12,
    content: @escaping (Color) -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let ink = LocalGlassColors.current.onGlass
    let lift = animateFloatState(lit ? liftedScale : 1)
    Box(
        modifier
            .graphicsLayer {
                $0.scaleX = CGFloat(lift.value)
                $0.scaleY = CGFloat(lift.value)
                $0.alpha = enabled ? 1 : 0.5
            }
            .heightIn(min: minHeight)
            .clip(.rounded(cornerRadius))
            .background(lit ? white : ink.copy(alpha: restingAlpha))
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                enabled: enabled,
                role: .button,
                onClick: onClick,
            )
            .padding(horizontal: horizontalPadding, vertical: verticalPadding),
        contentAlignment: contentAlignment,
    ) {
        content(lit ? black : ink)
    }
}
