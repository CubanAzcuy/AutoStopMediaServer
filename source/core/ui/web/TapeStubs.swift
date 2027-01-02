import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A tape is a few dozen elements in a browser, too many to make while a wall is thrown past: it is
/// a stub first.
let wallUsesStubs = true

/// A resting wall composes two windows ahead and one behind, as stubs, so that a scroll finds them
/// there.
func keepTapesReady(_ state: LazyGridState) {
    state.cacheWindow = LazyLayoutCacheWindow(aheadFraction: 2, behindFraction: 1)
}

// swiftlint:disable large_tuple - a local grouping of values
/// How far a wall has scrolled, in rows of `pitch`, and the index of the item in the middle of the
/// window.
func wallPosition(_ state: LazyGridState, pitch: CGFloat) -> (rows: Double, middle: Int, reach: Int)
{
    // swiftlint:enable large_tuple
    let layout = state.layoutInfo
    let first = state.firstVisibleItemIndex
    let columns = max(layout.maxSpan, 1)
    let visible = layout.visibleItemsInfo
    return (
        Double(first / columns) + Double(state.firstVisibleItemScrollOffset / max(pitch, 1)),
        visible.isEmpty ? first : visible[visible.count / 2].index,
        // Filled whole: what is in view and about a window on each side.
        max(visible.count, columns) * 3 / 2,
    )
}

/// Where tapes are not composed yet, the browser paints an empty one for each: `width` as the
/// wall's, `light` for a wall that is mostly rental cases, so that it doesn't flash from dark to
/// white.
@Composable
func WallPlaceholder(width: CGFloat, light: Bool, content: @escaping () -> Void) {
    let tape = remember("\(width) \(light)") { emptyTape(width: width, light: light) }
    CompositionLocalProvider(LocalLazyPlaceholder.provides(tape)) { content() }
}

/// A tape with nothing on it, plain to see on a dark backdrop and on a light one: a spine of card
/// or of dark stock with an edge, its picture window and the cassette's foot.
private func emptyTape(width: CGFloat, light: Bool) -> LazyPlaceholder {
    let height = width * CGFloat(vhsSpineAspect)
    let pad = width * 0.1
    let round = width * 0.04
    let window = CGSize(width: width - pad * 2, height: width - pad * 2)
    let body = light ? Color(0.93, 0.92, 0.89, 0.92) : Color(0.12, 0.12, 0.12, 0.72)
    let mark = light ? Color(0, 0, 0, 0.12) : Color(1, 1, 1, 0.22)
    let edge = light ? Color(0, 0, 0, 0.3) : Color(1, 1, 1, 0.35)
    return LazyPlaceholder(size: CGSize(width: width, height: height)) { scope in
        scope.drawRoundRect(body, cornerRadius: round)
        scope.drawRoundRect(
            Brush.verticalGradient([
                Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), Color(0, 0, 0, 0.22),
            ]),
            cornerRadius: round,
        )
        scope.drawRect(mark, topLeft: CGPoint(x: pad, y: pad), size: window)
        scope.drawRect(
            Color(0, 0, 0, 0.8),
            topLeft: CGPoint(x: 0, y: height - width * 0.2),
            size: CGSize(width: width, height: width * 0.2),
        )
        // The edge, inside the spine's box.
        scope.drawRoundRect(
            edge,
            topLeft: CGPoint(x: 0.75, y: 0.75),
            size: CGSize(width: width - 1.5, height: height - 1.5),
            cornerRadius: round,
            style: .stroke(width: 1.5),
        )
    }
}
