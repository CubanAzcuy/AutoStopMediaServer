import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A wall's tapes are whole from the start.
let wallUsesStubs = false

/// Only for stubs: not asked here.
func wallPosition(_ state: LazyGridState, pitch: CGFloat) -> (rows: Double, middle: Int) { (0, 0) }

@Composable
func WallPlaceholder(width: CGFloat, content: @escaping () -> Void) { content() }
