import SwiftMultiplatform

#if os(Android) || os(Linux)
import SwiftMultiplatformMaterial3
#endif

/// Whether an element shows its "focused" look: it has the focus (remote, keyboard) or a pointer is
/// over it. A finger or a button down on it is shown by `pressIndication()` instead, as Material
/// does: a look that changed under a finger would redraw the element mid-press. A pointer that the
/// element scrolls under doesn't light it until the scroll settles (`RestsHoverWhileScrolling`).
@Composable
public func isLit(_ source: MutableInteractionSource) -> Bool {
    let focused = source.collectIsFocusedAsState().value
    let hovered = source.collectIsHoveredAsState().value
    let moving = LocalScrollMoving.current
    let held = remember { HoverHeld() }
    // Whether it scrolls is read only under the pointer: a scroll starting or ending recomposes
    // that element alone.
    if !hovered {
        held.lit = false
    } else if !held.lit {
        held.lit = !(moving?.isMoving ?? false)
    }
    return focused || held.lit
}

/// As `isLit`, or a finger or button is down on it. For what follows the element without redrawing
/// it, such as the backdrop.
@Composable
public func isLitOrPressed(_ source: MutableInteractionSource) -> Bool {
    let lit = isLit(source)
    let pressed = source.collectIsPressedAsState().value
    return lit || pressed
}

/// How a glass control answers a press: Material's ripple, in white, on Android and Linux; the
/// system's highlight on Apple. Focus and hover are the control's own look, so the ripple leaves
/// them alone.
public func pressIndication() -> any Indication {
    #if os(Android) || os(Linux)
    ripple(color: Color(1, 1, 1, 1), enableFocusIndication: false, enableHoverIndication: false)
    #else
    HighlightIndication()
    #endif
}
