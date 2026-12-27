import SwiftMultiplatform
import SwiftMultiplatformRuntime

public let GlassInsetShape = Shape.rounded(2)

extension Modifier {
    /// Makes a box look pressed into the glass it sits on: a darker fill and a thin even edge. `depth` 0 to 1 scales the darkness.
    public __consuming func glassInset(shape: Shape = GlassInsetShape, depth: Float = 1) -> Modifier {
        let colors = LocalGlassColors.current
        return clip(shape)
            .background(colors.shade(0.28 * depth), in: shape)
            .border(1, Color(1, 1, 1, 0.14 * depth), shape: shape)
    }
}
