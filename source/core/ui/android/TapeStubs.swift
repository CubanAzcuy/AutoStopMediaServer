import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A wall's tapes are whole from the start.
let wallUsesStubs = false

/// Only for stubs: not asked here.
func wallPosition(_ state: LazyGridState, pitch: CGFloat) -> (rows: Double, middle: Int, reach: Int) { (0, 0, 0) }

func keepTapesReady(_ state: LazyGridState) {}

@Composable
func WallPlaceholder(width: CGFloat, light: Bool, content: @escaping () -> Void) { content() }
