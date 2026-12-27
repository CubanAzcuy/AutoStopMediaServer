// The phone's top bar is clear while its list is at the top; its glass fades in as content scrolls under it.

/// How far a list scrolls before the bar is all glass.
public let topBarGlassDistance = 24.0

/// How much glass the bar shows, 0 (clear) to 1, over a list whose first visible item is `firstItem`, scrolled `offset` into it.
public func topBarGlass(firstItem: Int, offset: Double) -> Float {
    if firstItem > 0 { return 1 }
    return Float(min(max(offset / topBarGlassDistance, 0), 1))
}
