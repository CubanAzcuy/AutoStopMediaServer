import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

public let GlassInsetShape = Shape.rounded(2)

extension Modifier {
    /// Makes a box look pressed into the glass it sits on: a darker fill, a soft shadow from the
    /// rim into it (the same on every side) and a thin even edge. `depth` 0 to 1 scales the
    /// darkness and the shadow.
    public __consuming func glassInset(shape: Shape = GlassInsetShape, depth: Float = 1) -> Modifier
    {
        let colors = LocalGlassColors.current
        return clip(shape)
            .background(colors.shade(0.28 * depth), shape: shape)
            .innerShadow(shape, GraphicsShadow(radius: 5, color: Color(0, 0, 0, 0.3 * depth)))
            .border(1, Color(1, 1, 1, 0.14 * depth), shape: shape)
    }
}
