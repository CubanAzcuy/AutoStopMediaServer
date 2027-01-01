import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The app's buttons. On an iPhone, an iPad and a Mac they are the library's Cupertino glass ones; an Apple TV keeps the app's own, which
// each function here gets as `own`. `android/PlatformButtons.swift` and `linux/PlatformButtons.swift` have the same signatures.

#if os(iOS)

/// Across the library's large round button.
private let circleSize: CGFloat = 46

/// A button with a label, and an icon before it: the library's glass button, tinted where it's the main one.
@Composable
func PlatformGlassButton(_ label: String, onClick: @escaping () -> Void, modifier: Modifier, enabled: Bool, prominent: Bool,
                         iconSpacing: CGFloat, icon: (() -> Void)?, own: () -> Void) {
    let style: ButtonStyle = prominent ? .glassProminent : .glass
    let opener = sheetOpenerModifier()
    if let icon {
        Button(action: onClick, modifier: modifier.then(opener), style: style, controlSize: .large, enabled: enabled) {
            Row(spacing: iconSpacing, verticalAlignment: .center) {
                icon()
                Text(label, maxLines: 1)
            }
        }
    } else {
        Button(label, modifier: modifier.then(opener), style: style, controlSize: .large, enabled: enabled, onClick: onClick)
    }
}

/// A button around an icon: the library's round glass one, which opens into a capsule with its `label` while focused. A Mac's is a
/// capsule either way.
@Composable
func PlatformCircleButton(_ label: String, onClick: @escaping () -> Void, modifier: Modifier, labelBeforeIcon: Bool, prominent: Bool,
                          icon: @escaping () -> Void, own: () -> Void) {
    let focused = remember { mutableStateOf(false) }
    let opened = focused.value && !label.isEmpty
    let named = modifier
        .onFocusChanged { focused.value = $0.isFocused }
        .semantics { if !label.isEmpty { $0.contentDescription = label } }
    Button(action: onClick, modifier: named, style: prominent ? .glassProminent : .glass, controlSize: .large,
           borderShape: opened ? .capsule : .circle) {
        Row(spacing: 8, verticalAlignment: .center) {
            if opened && labelBeforeIcon { Text(label, maxLines: 1) }
            icon()
            if opened && !labelBeforeIcon { Text(label, maxLines: 1) }
        }
    }
}

/// The size of `PlatformCircleButton`, where it isn't the app's own. A Mac's is no higher than the app's.
@Composable
func platformCircleButtonSize() -> CGFloat? {
    #if targetEnvironment(macCatalyst)
    return nil
    #else
    return circleSize
    #endif
}

/// A small chip to press: the library's small glass button. `content` gets the button's ink.
@Composable
func PlatformChipButton(onClick: @escaping () -> Void, enabled: Bool, content: @escaping (Color) -> Void, own: () -> Void) {
    Button(action: onClick, style: .glass, controlSize: .small, enabled: enabled) {
        InButtonInk(content)
    }
}

@Composable
private func InButtonInk(_ content: @escaping (Color) -> Void) {
    content(LocalContentColor.current)
}

#else

@Composable
func PlatformGlassButton(_ label: String, onClick: @escaping () -> Void, modifier: Modifier, enabled: Bool, prominent: Bool,
                         iconSpacing: CGFloat, icon: (() -> Void)?, own: () -> Void) {
    own()
}

@Composable
func PlatformCircleButton(_ label: String, onClick: @escaping () -> Void, modifier: Modifier, labelBeforeIcon: Bool, prominent: Bool,
                          icon: @escaping () -> Void, own: () -> Void) {
    own()
}

@Composable
func platformCircleButtonSize() -> CGFloat? { nil }

@Composable
func PlatformChipButton(onClick: @escaping () -> Void, enabled: Bool, content: @escaping (Color) -> Void, own: () -> Void) {
    own()
}

#endif
