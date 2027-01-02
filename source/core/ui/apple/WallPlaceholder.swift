import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A wall's tapes are all there as it scrolls: nothing stands in for them.
@Composable
func WallPlaceholder(width: CGFloat, light: Bool, content: @escaping () -> Void) { content() }
