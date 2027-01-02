import SwiftMultiplatform
import SwiftMultiplatformRuntime

// While a list scrolls under a pointer (a wheel, a trackpad) the cards going past don't take the
// hover: none widens, shows its title panel or recolours the background. The one under the pointer
// once the scroll has settled does. Focus is not affected.

/// How long after a scroll ends the hover comes back: a mouse wheel's notches are each a scroll of
/// their own.
private let settleNanos: UInt64 = 150_000_000

/// Whether a list here, or one around it, is scrolling.
/// Written on the main thread only.
final class ScrollMoving: @unchecked Sendable {
    let own = mutableStateOf(false)
    private let outer: ScrollMoving?

    init(outer: ScrollMoving?) { self.outer = outer }

    var isMoving: Bool { own.value || outer?.isMoving == true }
}

let LocalScrollMoving = staticCompositionLocalOf { ScrollMoving?.none }

/// Whether a hovered element has lit: kept through a scroll that starts with the pointer already on
/// it. Not state: read as it is composed.
final class HoverHeld {
    var lit = false
}

/// `content`, a list that scrolls, whose elements take no new hover while it does. `scrolling`: its
/// state's `isScrollInProgress`, read away from composition; `list` is that state, so another one
/// is watched afresh.
@Composable
public func RestsHoverWhileScrolling(
    _ list: AnyObject,
    scrolling: @escaping () -> Bool,
    content: @escaping () -> Void,
) {
    let outer = LocalScrollMoving.current
    let moving = remember(outer.map { ObjectIdentifier($0) }) { ScrollMoving(outer: outer) }
    LaunchedEffect(ObjectIdentifier(list), ObjectIdentifier(moving)) { _ in
        let flow: SnapshotFlow<Bool> = snapshotFlow { scrolling() }
        await flow.collectLatest { now in
            if !now { try? await Task.sleep(nanoseconds: settleNanos) }
            if !Task.isCancelled { moving.own.value = now }
        }
    }
    CompositionLocalProvider(LocalScrollMoving.provides(moving)) { content() }
}
