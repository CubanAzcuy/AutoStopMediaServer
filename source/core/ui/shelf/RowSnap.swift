import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A row's swipe ends on a card: at the `centre`, else with its leading edge at the row's start. `firm`: only a real flick moves on a
/// card; a gentler one settles on the card nearest.
@Composable
func rememberRowSnap(_ listState: LazyListState, centre: Bool = false, firm: Bool = false)
    -> FlingBehavior
{
    let snap =
        centre
        ? rememberSnapFlingBehavior(lazyListState: listState, snapPosition: .center)
        : rememberSnapFlingBehavior(lazyListState: listState, snapPosition: .start)
    // The library's fling speed is in points a second, as `firmFlickSpeed` is.
    return firm ? FirmSnap(snap: snap, least: CGFloat(firmFlickSpeed)) : snap
}

/// A snap that takes slow flicks as none.
private final class FirmSnap: FlingBehavior {
    let snap: FlingBehavior
    let least: CGFloat

    init(snap: FlingBehavior, least: CGFloat) {
        self.snap = snap
        self.least = least
    }

    @MainActor func performFling(
        _ scope: ScrollScope,
        initialVelocity: CGFloat,
        clock: FrameClock?,
    ) async -> CGFloat {
        await snap.performFling(
            scope,
            initialVelocity: CGFloat(flickSpeed(Double(initialVelocity), least: Double(least))),
            clock: clock,
        )
    }
}
