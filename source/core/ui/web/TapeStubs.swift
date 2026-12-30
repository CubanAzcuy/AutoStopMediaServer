import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A tape is a few dozen elements in a browser, too many to make while a wall is thrown past: it is a stub first.
let wallUsesStubs = true

/// How far a wall has scrolled, in rows of `pitch`, and the index of the item in the middle of the window.
func wallPosition(_ state: LazyGridState, pitch: CGFloat) -> (rows: Double, middle: Int) {
    let layout = state.layoutInfo
    let first = state.firstVisibleItemIndex, columns = max(layout.maxSpan, 1)
    let visible = layout.visibleItemsInfo
    return (Double(first / columns) + Double(state.firstVisibleItemScrollOffset / max(pitch, 1)),
            visible.isEmpty ? first : visible[visible.count / 2].index)
}

/// Where tapes are not composed yet, the browser paints an empty one for each: `width` as the wall's.
@Composable
func WallPlaceholder(width: CGFloat, content: @escaping () -> Void) {
    let tape = remember(width) { emptyTape(width: width) }
    CompositionLocalProvider(LocalLazyPlaceholder.provides(tape)) { content() }
}

/// A tape with nothing on it, plain to see on a dark backdrop and on a light one: a dark spine with a light edge, its picture window
/// and the cassette's foot.
private func emptyTape(width: CGFloat) -> LazyPlaceholder {
    let height = width * CGFloat(vhsSpineAspect), pad = width * 0.1, round = width * 0.04
    let window = CGSize(width: width - pad * 2, height: width - pad * 2)
    return LazyPlaceholder(size: CGSize(width: width, height: height)) { scope in
        scope.drawRoundRect(Color(0.12, 0.12, 0.12, 0.72), cornerRadius: round)
        scope.drawRoundRect(Brush.verticalGradient([Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), Color(0, 0, 0, 0.25)]), cornerRadius: round)
        scope.drawRect(Color(1, 1, 1, 0.22), topLeft: CGPoint(x: pad, y: pad), size: window)
        scope.drawRect(Color(0, 0, 0, 0.75), topLeft: CGPoint(x: 0, y: height - width * 0.2), size: CGSize(width: width, height: width * 0.2))
        // The edge, inside the spine's box.
        scope.drawRoundRect(Color(1, 1, 1, 0.35), topLeft: CGPoint(x: 0.75, y: 0.75), size: CGSize(width: width - 1.5, height: height - 1.5),
                            cornerRadius: round, style: .stroke(width: 1.5))
    }
}
