import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The app's own glass button. The library has a `GlassButton` too, which only answers focus; this
// one also lights under a pointer and a finger, takes the app's type and draws the SHIELD's glass,
// so it has a name of its own.

private let buttonShape = Shape.rounded(14)

/// A standalone glass button: the platform's own (`PlatformGlassButton`), else the app's, where
/// focus, hover and press lift it and brighten its edge. An optional `icon` sits before the label.
/// `prominent`: the screen's main one, tinted where the platform does that.
/// composelint:ignore ModifierNotUsedAtRoot, ModifierReused - one is drawn
@Composable
public func HourGlassButton(
    _ label: String,
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    enabled: Bool = true,
    prominent: Bool = false,
    contentAlignment: Alignment = .center,
    iconSpacing: CGFloat = 10,
    icon: (() -> Void)? = nil,
) {
    PlatformGlassButton(
        label,
        onClick: onClick,
        enabled: enabled,
        prominent: prominent,
        iconSpacing: iconSpacing,
        modifier: modifier,
        icon: icon,
    ) {
        OwnGlassButton(
            label,
            hazeState: hazeState,
            onClick: onClick,
            enabled: enabled,
            contentAlignment: contentAlignment,
            iconSpacing: iconSpacing,
            modifier: modifier,
            icon: icon,
        )
    }
}

@Composable
private func OwnGlassButton(
    _ label: String,
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    enabled: Bool,
    contentAlignment: Alignment,
    iconSpacing: CGFloat,
    modifier: Modifier = .empty,
    icon: (() -> Void)?,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let colors = LocalGlassColors.current
    let lift = animateFloatState(lit ? 1.03 : 1)
    let shadow = Color(0xFF0A_1030).copy(alpha: 0.35)
    let tint = buttonTint(lit: lit, isDark: colors.isDark)
    let opener = sheetOpenerModifier()
    Box(
        modifier
            .then(opener)
            .graphicsLayer {
                $0.scaleX = CGFloat(lift.value)
                $0.scaleY = CGFloat(lift.value)
                $0.alpha = enabled ? 1 : 0.5
                // The shadow is part of this layer, lit or not: a modifier that comes and goes
                // would rebuild the click under a finger.
                $0.shadowElevation = lit ? 6 : 0
                $0.shape = buttonShape
                $0.clip = false
                $0.ambientShadowColor = shadow
                $0.spotShadowColor = shadow
            }
            .clip(buttonShape)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                enabled: enabled,
                role: .button,
                onClick: onClick,
            )
            .hourGlass(
                hazeState,
                shape: buttonShape,
                tint: tint,
                blurRadius: lit ? 16 : 6,
                borderAlpha: lit ? 0.5 : 0.35,
            )
            .padding(horizontal: 28, vertical: 12),
        contentAlignment: contentAlignment,
    ) {
        ButtonFace(label, iconSpacing: iconSpacing, icon: icon)
    }
}

private func buttonTint(lit: Bool, isDark: Bool) -> Color {
    if lit { return (isDark ? Color(0xFFB8_C0E8) : Color(0xFF3A_4670)).copy(alpha: 0.2) }
    return isDark
        ? Color(0xFFE6_E6E6).copy(alpha: 0.22) : Color(0xFF20_2020).copy(alpha: 0.36)
}

@Composable
private func ButtonFace(_ label: String, iconSpacing: CGFloat, icon: (() -> Void)?) {
    let colors = LocalGlassColors.current
    Row(spacing: iconSpacing, verticalAlignment: .center) {
        icon?()
        BasicText(
            label,
            style: LocalAppTypography.current.labelLarge.copy(color: colors.onGlass),
            maxLines: 1,
        )
    }
}
