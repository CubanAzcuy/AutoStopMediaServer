import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

public let GlassPillShape = Shape.rounded(14)

extension Modifier {
    /// The glass pill behind a selectable item (tray tabs, segments, chips). Selected: a soft pill
    /// with a brighter edge, also when focused. Focused: a fainter fill, no edge. Neither: nothing.
    /// Focus never changes the selection; only a click does.
    public __consuming func glassPill(
        _ hazeState: HazeState,
        selected: Bool,
        focused: Bool,
        shape: Shape = GlassPillShape,
        file: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column,
    ) -> Modifier {
        let colors = LocalGlassColors.current
        if selected {
            return hourGlass(
                hazeState,
                shape: shape,
                tint: colors.tint(0.22),
                blurRadius: 8,
                borderAlpha: 0.5,
                file: file,
                line: line,
                column: column,
            )
        }
        if focused {
            return hourGlass(
                hazeState,
                shape: shape,
                tint: colors.tint(colors.isDark ? 0.12 : 0.14),
                blurRadius: 8,
                file: file,
                line: line,
                column: column,
            )
        }
        return self
    }
}
