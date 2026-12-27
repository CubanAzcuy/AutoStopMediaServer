import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The app's own glass button. The library has a `GlassButton` too, which only answers focus; this one also lights under a pointer and a
// finger, takes the app's type and draws the SHIELD's glass, so it has a name of its own.

private let buttonShape = Shape.rounded(14)

/// A standalone glass button. Focus, hover and press lift it and brighten its edge. An optional `icon` sits before the label.
@Composable
public func HourGlassButton(_ label: String, hazeState: HazeState, onClick: @escaping () -> Void, modifier: Modifier = .empty,
                            enabled: Bool = true, contentAlignment: Alignment = .center, iconSpacing: CGFloat = 10,
                            icon: (() -> Void)? = nil) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let colors = LocalGlassColors.current
    let lift = animateFloatState(lit ? 1.03 : 1)
    let shadow = Color(0xFF0A1030).copy(alpha: 0.35)
    let litTint = (colors.isDark ? Color(0xFFB8C0E8) : Color(0xFF3A4670)).copy(alpha: 0.2)
    let restingTint = colors.isDark ? Color(0xFFE6E6E6).copy(alpha: 0.22) : Color(0xFF202020).copy(alpha: 0.36)
    let opener = sheetOpenerModifier()
    Box(modifier
        .then(opener)
        .graphicsLayer {
            $0.scaleX = CGFloat(lift.value)
            $0.scaleY = CGFloat(lift.value)
            $0.alpha = enabled ? 1 : 0.5
            // The shadow is part of this layer, lit or not: a modifier that comes and goes would rebuild the click under a finger.
            $0.shadowElevation = lit ? 6 : 0
            $0.shape = buttonShape
            $0.clip = false
            $0.ambientShadowColor = shadow
            $0.spotShadowColor = shadow
        }
        .clip(buttonShape)
        .clickable(interactionSource: source, indication: pressIndication(), enabled: enabled, role: .button, onClick: onClick)
        .hourGlass(hazeState, shape: buttonShape, tint: lit ? litTint : restingTint, blurRadius: lit ? 16 : 6,
                   borderAlpha: lit ? 0.5 : 0.35)
        .padding(horizontal: 28, vertical: 12), contentAlignment: contentAlignment) {
        Row(spacing: iconSpacing, verticalAlignment: .center) {
            icon?()
            BasicText(label, style: LocalAppTypography.current.labelLarge.copy(color: colors.onGlass), maxLines: 1)
        }
    }
}
