import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A wall's tapes are whole from the start.
let wallUsesStubs = false

// swiftlint:disable large_tuple - a local grouping of values
/// Only for stubs: not asked here.
func wallPosition(_ state: LazyGridState, pitch: CGFloat) -> (rows: Double, middle: Int, reach: Int)
{ (0, 0, 0) }
// swiftlint:enable large_tuple

func keepTapesReady(_ state: LazyGridState) {}

@Composable
func WallPlaceholder(width: CGFloat, light: Bool, content: @escaping () -> Void) { content() }
