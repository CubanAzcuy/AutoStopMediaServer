// The phone's top bar is clear while its list is at the top; its glass fades in as content scrolls
// under it.

/// How far a list scrolls before the bar is all glass.
public let topBarGlassDistance = 24.0

/// How much glass the bar shows, 0 (clear) to 1, over a list whose first visible item is
/// `firstItem`, scrolled `offset` into it.
public func topBarGlass(firstItem: Int, offset: Double) -> Float {
    if firstItem > 0 { return 1 }
    return Float(min(max(offset / topBarGlassDistance, 0), 1))
}

/// How much of the page's name the bar shows, 0 to 1, as its big title goes under the bar: it comes
/// over the last `topBarGlassDistance` before the title's foot (`titleFoot`) reaches the bar's
/// (`barFoot`), and never shows more than the `glass`, so not at the top. `headerGone`: the title
/// has left the list altogether. Nil: not measured yet.
public func topBarName(glass: Float, titleFoot: Double?, barFoot: Double?, headerGone: Bool)
    -> Float
{
    if headerGone { return 1 }
    guard let titleFoot, let barFoot else { return 0 }
    return min(
        glass,
        Float(min(max((barFoot + topBarGlassDistance - titleFoot) / topBarGlassDistance, 0), 1)),
    )
}
