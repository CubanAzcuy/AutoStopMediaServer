import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A wall's tapes are whole from the start.
let wallUsesStubs = false

/// Only for stubs: not asked here.
func wallPosition(_ state: LazyGridState, pitch: CGFloat) -> WallPosition {
    WallPosition(rows: 0, middle: 0, reach: 0)
}

func keepTapesReady(_ state: LazyGridState) {}

@Composable
func WallPlaceholder(width: CGFloat, light: Bool, content: @escaping () -> Void) { content() }
