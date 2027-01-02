/// The three forms a screen can have a layout of its own for. A screen without one for a form falls
/// back: desktop to the TV's, and every form to the general screen (the build writes that chooser
/// from the folders `phone`, `tv` and `desktop`).
public enum ScreenForm: Equatable, Sendable { case phone, tv, desktop }

/// `phone`: a compact window that isn't a TV (the phone layout). `tv`: a TV. `desktop`: every other
/// wide window: a Mac, Linux, a tablet.
public func screenForm(device: DeviceKind, window: WindowClass) -> ScreenForm {
    if device == .tv { return .tv }
    return layoutStyle(device: device, window: window) == .phone ? .phone : .desktop
}
