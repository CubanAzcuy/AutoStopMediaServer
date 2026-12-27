import SwiftMultiplatform

/// Whether an element shows its "focused" look: it has the focus (remote, keyboard), a pointer is over it, or a finger or button is down
/// on it.
public func isLit(_ source: MutableInteractionSource) -> Bool {
    let focused = source.collectIsFocusedAsState().value
    let hovered = source.collectIsHoveredAsState().value
    let pressed = source.collectIsPressedAsState().value
    return focused || hovered || pressed
}
