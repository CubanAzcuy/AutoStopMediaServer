import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Android, Android TV: the app's own buttons. The signatures of `apple/PlatformButtons.swift`.

@Composable
func PlatformGlassButton(
    _ label: String,
    onClick: @escaping () -> Void,
    enabled: Bool,
    prominent: Bool,
    iconSpacing: CGFloat,
    modifier: Modifier = .empty,
    icon: (() -> Void)?,
    own: () -> Void,
) {
    own()
}

@Composable
func PlatformCircleButton(
    _ label: String,
    onClick: @escaping () -> Void,
    labelBeforeIcon: Bool,
    prominent: Bool,
    modifier: Modifier = .empty,
    icon: @escaping () -> Void,
    own: () -> Void,
) {
    own()
}

@Composable
func platformCircleButtonSize() -> CGFloat? { nil }

@Composable
public func PlatformChipButton(
    onClick: @escaping () -> Void,
    enabled: Bool,
    content: @escaping (Color) -> Void,
    own: () -> Void,
) {
    own()
}
