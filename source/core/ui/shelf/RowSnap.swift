import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A row's swipe ends on a card: at the `centre`, else with its leading edge at the row's start.
@Composable
func rememberRowSnap(_ listState: LazyListState, centre: Bool = false) -> FlingBehavior {
    centre ? rememberSnapFlingBehavior(lazyListState: listState, snapPosition: .center)
           : rememberSnapFlingBehavior(lazyListState: listState, snapPosition: .start)
}
