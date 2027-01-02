import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

// The app's buttons, looking as the system's own. On an iPhone and an iPad they are the library's
// glass ones; on a Mac push buttons, and glass only for the round ones, which are toolbar items
// there. An Apple TV keeps the app's own, which each function here gets as `own`.
// `android/PlatformButtons.swift` and `linux/PlatformButtons.swift` have the same signatures.

#if os(iOS)

#if targetEnvironment(macCatalyst)
/// Across a round button: a Mac's extra large one, as a toolbar's items.
private let circleSize: CGFloat = 36
private var circleControlSize: ControlSize { .extraLarge }
private var chipControlSize: ControlSize { .small }
private var chipStyle: ButtonStyle { .gray }
/// Between a push button's icon and its title, as AppKit has it.
private let macIconSpacing: CGFloat = 5
#else
/// Across the library's large round button.
private let circleSize: CGFloat = 46
private var circleControlSize: ControlSize { .large }
private var chipControlSize: ControlSize { .small }
private var chipStyle: ButtonStyle { .glass }
#endif

/// A form's or a page's button: a Mac's push button, filled with the accent where it's the main
/// one; elsewhere the glass one.
func platformButtonStyle(prominent: Bool) -> ButtonStyle {
    #if targetEnvironment(macCatalyst)
    return prominent ? .borderedProminent : .bordered
    #else
    return prominent ? .glassProminent : .glass
    #endif
}

/// A button with a label, and an icon before it: the system's, tinted where it's the main one.
@Composable
func PlatformGlassButton(
    _ label: String,
    onClick: @escaping () -> Void,
    enabled: Bool,
    prominent: Bool,
    iconSpacing: CGFloat,
    modifier: Modifier = .empty,
    icon: (() -> Void)?,
    own: (Modifier) -> Void,
) {
    let style = platformButtonStyle(prominent: prominent)
    #if targetEnvironment(macCatalyst)
    let spacing = macIconSpacing
    #else
    let spacing = iconSpacing
    #endif
    let opener = sheetOpenerModifier()
    if let icon {
        Button(
            action: onClick,
            modifier: modifier.then(opener),
            style: style,
            controlSize: .large,
            enabled: enabled,
        ) {
            Row(spacing: spacing, verticalAlignment: .center) {
                icon()
                Text(label, maxLines: 1)
            }
        }
    } else {
        Button(
            label,
            modifier: modifier.then(opener),
            style: style,
            controlSize: .large,
            enabled: enabled,
            onClick: onClick,
        )
    }
}

/// A button around an icon: the library's round glass one, which opens into a capsule with its
/// `label` while focused.
@Composable
func PlatformCircleButton(
    _ label: String,
    onClick: @escaping () -> Void,
    labelBeforeIcon: Bool,
    prominent: Bool,
    modifier: Modifier = .empty,
    icon: @escaping () -> Void,
    own: (Modifier) -> Void,
) {
    let focused = remember { mutableStateOf(false) }
    let opened = focused.value && !label.isEmpty
    let named =
        modifier
        .onFocusChanged { focused.value = $0.isFocused }
        .semantics { if !label.isEmpty { $0.contentDescription = label } }
    Button(
        action: onClick,
        modifier: named,
        style: prominent ? .glassProminent : .glass,
        controlSize: circleControlSize,
        borderShape: opened ? .capsule : .circle,
    ) {
        Row(spacing: 8, verticalAlignment: .center) {
            if opened && labelBeforeIcon { Text(label, maxLines: 1) }
            icon()
            if opened && !labelBeforeIcon { Text(label, maxLines: 1) }
        }
    }
}

/// The size of `PlatformCircleButton`, where it isn't the app's own.
@Composable
func platformCircleButtonSize() -> CGFloat? { circleSize }

/// A small chip to press: the system's small button. `content` gets the button's ink.
@Composable
public func PlatformChipButton(
    onClick: @escaping () -> Void,
    enabled: Bool,
    content: @escaping (Color) -> Void,
    modifier: Modifier = .empty,
    own: (Modifier) -> Void,
) {
    Button(
        action: onClick,
        modifier: modifier,
        style: chipStyle,
        controlSize: chipControlSize,
        enabled: enabled,
    ) {
        InButtonInk(content)
    }
}

@Composable
private func InButtonInk(_ content: @escaping (Color) -> Void) {
    content(LocalContentColor.current)
}

#else

@Composable
func PlatformGlassButton(
    _ label: String,
    onClick: @escaping () -> Void,
    enabled: Bool,
    prominent: Bool,
    iconSpacing: CGFloat,
    modifier: Modifier = .empty,
    icon: (() -> Void)?,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
func PlatformCircleButton(
    _ label: String,
    onClick: @escaping () -> Void,
    labelBeforeIcon: Bool,
    prominent: Bool,
    modifier: Modifier = .empty,
    icon: @escaping () -> Void,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
func platformCircleButtonSize() -> CGFloat? { nil }

@Composable
public func PlatformChipButton(
    onClick: @escaping () -> Void,
    enabled: Bool,
    content: @escaping (Color) -> Void,
    modifier: Modifier = .empty,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

#endif
