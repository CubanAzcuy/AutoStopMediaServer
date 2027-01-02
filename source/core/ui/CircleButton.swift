import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A button around an icon: the platform's own (`PlatformCircleButton`), else the library's
/// `CircleGlassButton`. `label` is what a screen reader says, and shows beside the icon while
/// focused. `prominent`: the screen's main one, tinted where the platform does that.
@Composable  // composelint:ignore ModifierNotUsedAtRoot, ModifierReused - one is drawn
public func HourGlassCircleButton(
    label: String,
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    labelBeforeIcon: Bool = false,
    prominent: Bool = false,
    icon: @escaping () -> Void,
) {
    PlatformCircleButton(
        label,
        onClick: onClick,
        labelBeforeIcon: labelBeforeIcon,
        prominent: prominent,
        modifier: modifier,
        icon: icon,
    ) {
        CircleGlassButton(
            label: label,
            hazeState: hazeState,
            onClick: onClick,
            modifier: modifier,
            labelBeforeIcon: labelBeforeIcon,
            icon: icon,
        )
    }
}
