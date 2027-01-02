/// What kind of thing the app runs on. Screens ask this, never the platform's name.
public enum DeviceKind: Equatable, Sendable { case tv, phone, desk }

/// What moves the app just now.
public enum InputStyle: Equatable, Sendable { case remote, touch, pointer }

/// What the last pointer event came from.
public enum PointerKind: Equatable, Sendable { case finger, mouse }

/// The window's width class: compact under 600, medium 600 to 839, expanded from 840.
public enum WindowClass: Equatable, Sendable {
    case compact, medium, expanded

    public static let mediumLowerBound: Double = 600
    public static let expandedLowerBound: Double = 840

    /// A phone turned sideways is wide but low (Google's compact height, under 480): it stays
    /// compact, so it keeps the phone's layout.
    public init(width: Double, height: Double, device: DeviceKind) {
        if device == .phone && height < 480 { self = .compact } else { self.init(width: width) }
    }

    public init(width: Double) {
        self =
            width < Self.mediumLowerBound
            ? .compact : width < Self.expandedLowerBound ? .medium : .expanded
    }
}

/// The app's two layouts, chosen by size. `phone`: a compact window that isn't a TV. `tv`: a TV,
/// and any wider window (tablet, Mac, Linux). Screens ask this for their layout, and `DeviceKind`
/// only for sizes and for focus or touch.
public enum LayoutStyle: Equatable, Sendable { case phone, tv }

public func layoutStyle(device: DeviceKind, window: WindowClass) -> LayoutStyle {
    device != .tv && window == .compact ? .phone : .tv
}

/// Whether a screen draws a Back button: the TV style worked by touch or a mouse. A remote and a
/// keyboard have their Back key, and the phone style has its own bar, except where the app's bar
/// stands on the line of a window's buttons (`onButtonsLine`, a Mac): there it is the same button
/// in a window of any size.
public func showsBackButton(layout: LayoutStyle, input: InputStyle, onButtonsLine: Bool = false)
    -> Bool
{
    (layout == .tv || onButtonsLine) && input != .remote
}

/// How a sheet shows: a panel at the side in the TV style, from the bottom in the phone style.
/// `center` is for a sheet that asks for it.
public enum SheetPlacement: Equatable, Sendable { case side, bottom, center }

/// A television is moved by its remote. Elsewhere it is what was used last, and before that a
/// finger on a phone and a mouse on a desk.
public func inputStyle(device: DeviceKind, lastPointer: PointerKind?) -> InputStyle {
    if device == .tv { return .remote }
    switch lastPointer {
        case .finger: return .touch
        case .mouse: return .pointer
        case nil: return device == .desk ? .pointer : .touch
    }
}

/// The room left at each side of a screen: 48 on TV, 16 in a compact window, 24 to 32 otherwise.
public func sidePadding(device: DeviceKind, window: WindowClass) -> Double {
    if device == .tv { return 48 }
    switch window {
        case .compact: return 16
        case .medium: return 24
        case .expanded: return 32
    }
}

public func sheetPlacement(device: DeviceKind, window: WindowClass) -> SheetPlacement {
    layoutStyle(device: device, window: window) == .phone ? .bottom : .side
}
