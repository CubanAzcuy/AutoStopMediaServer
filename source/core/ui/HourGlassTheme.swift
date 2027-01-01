import SwiftMultiplatform
import SwiftMultiplatformRuntime

public let LocalDeviceKind = compositionLocalOf { DeviceKind.phone }
public let LocalWindowClass = compositionLocalOf { WindowClass.compact }
public let LocalInputStyle = compositionLocalOf { InputStyle.touch }
/// Which of the app's two layouts to draw.
public let LocalLayoutStyle = compositionLocalOf { LayoutStyle.phone }
/// The form a screen with a layout for each form draws (`screen-fallback.json`).
public let LocalScreenForm = compositionLocalOf { ScreenForm.phone }

/// What every screen of the app stands in: it works out the device, the window and what moves the app, and provides them with the glass
/// colours and the typography. Screens ask these, never the platform.
@Composable
public func HourGlassTheme(colors: GlassColors = GlassColors(), content: @escaping () -> Void) {
    let device = platformDeviceKind()
    let size = LocalWindowInfo.current.containerSize
    let windowClass = WindowClass(width: Double(size.width), height: Double(size.height), device: device)
    let lastPointer = remember { mutableStateOf(nil as PointerKind?) }
    let typography = remember(device) { appTypography(device: device) }
    CompositionLocalProvider(LocalDeviceKind.provides(device),
                             LocalWindowClass.provides(windowClass),
                             LocalLayoutStyle.provides(layoutStyle(device: device, window: windowClass)),
                             LocalScreenForm.provides(screenForm(device: device, window: windowClass)),
                             LocalInputStyle.provides(inputStyle(device: device, lastPointer: lastPointer.value)),
                             LocalGlassColors.provides(colors),
                             LocalAppTypography.provides(typography)) {
        PlatformTheme {
            Box(Modifier.empty.fillMaxSize().trackingPointer(lastPointer)) { content() }
        }
    }
}

/// The room to leave at each side of a screen.
@Composable
public func screenSidePadding() -> CGFloat {
    CGFloat(sidePadding(device: LocalDeviceKind.current, window: LocalWindowClass.current))
}

extension Modifier {
    /// Notes whether a finger or a mouse was used last. It only looks: it takes nothing from what is under it.
    __consuming func trackingPointer(_ lastPointer: MutableState<PointerKind?>) -> Modifier {
        pointerInput(true) { scope in
            try await scope.awaitPointerEventScope { events in
                while true {
                    let event = try await events.awaitPointerEvent(.initial)
                    guard let type = event.changes.first?.type else { continue }
                    let kind: PointerKind = type == .mouse ? .mouse : .finger
                    if lastPointer.value != kind { lastPointer.value = kind }
                }
            }
        }
    }
}
