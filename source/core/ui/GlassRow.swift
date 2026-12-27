import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let rowShape = Shape.rounded(16)
private let white = Color(0xFFFFFFFF)
private let black = Color(0xFF000000)

/// A row or key to pick, inside a glass card or sheet (it doesn't blur again): faint at rest, white with black ink when focused, hovered or
/// pressed. `content` gets the ink to draw with. At least `minHeight` high.
@Composable
public func HourGlassRow(onClick: @escaping () -> Void, modifier: Modifier = .empty, minHeight: CGFloat = 48, enabled: Bool = true,
                         contentAlignment: Alignment = .centerStart, content: @escaping (Color) -> Void) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let ink = LocalGlassColors.current.onGlass
    let lift = animateFloatState(lit ? 1.02 : 1)
    Box(modifier
        .graphicsLayer {
            $0.scaleX = CGFloat(lift.value)
            $0.scaleY = CGFloat(lift.value)
            $0.alpha = enabled ? 1 : 0.5
        }
        .heightIn(min: minHeight)
        .clip(rowShape)
        .background(lit ? white : ink.copy(alpha: 0.08))
        .clickable(interactionSource: source, indication: pressIndication(), enabled: enabled, role: .button, onClick: onClick)
        .padding(horizontal: 18, vertical: 12), contentAlignment: contentAlignment) {
        content(lit ? black : ink)
    }
}
