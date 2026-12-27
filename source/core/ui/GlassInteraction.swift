import SwiftMultiplatform

/// Whether an element shows its "focused" look: it has the focus (remote, keyboard) or a pointer is over it. A finger or a button down on it
/// is shown by `pressIndication()` instead, as Material does: a look that changed under a finger would redraw the element mid-press.
public func isLit(_ source: MutableInteractionSource) -> Bool {
    let focused = source.collectIsFocusedAsState().value
    let hovered = source.collectIsHoveredAsState().value
    return focused || hovered
}

/// As `isLit`, or a finger or button is down on it. For what follows the element without redrawing it, such as the backdrop.
public func isLitOrPressed(_ source: MutableInteractionSource) -> Bool {
    let lit = isLit(source)
    let pressed = source.collectIsPressedAsState().value
    return lit || pressed
}

/// How a glass control answers a press: Material's ripple, in white, on Android and Linux; the system's highlight on Apple. Focus and hover
/// are the control's own look, so the ripple leaves them alone.
public func pressIndication() -> any Indication {
    #if os(Android) || os(Linux)
    ripple(color: Color(1, 1, 1, 1), enableFocusIndication: false, enableHoverIndication: false)
    #else
    HighlightIndication()
    #endif
}
