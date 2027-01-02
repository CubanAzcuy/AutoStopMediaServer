import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let panelCorner: CGFloat = 28

/// A glass side panel that slides in from `side` and out again. It doesn't block what is beside it.
/// Put list options and `CircleGlassButton`s in `content`. The app's own, as the library's
/// `SidePanel` is darker.
@Composable
public func HourGlassSidePanel(
    visible: Bool,
    side: PanelSide,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    size: PanelSize = .medium,
    content: @escaping () -> Void,
) {
    let colors = LocalGlassColors.current
    let fromStart = side == .start
    let shape: Shape =
        fromStart
        ? .rounded(topEnd: panelCorner, bottomEnd: panelCorner)
        : .rounded(topStart: panelCorner, bottomStart: panelCorner)
    AnimatedVisibility(
        visible,
        modifier: modifier.padding(vertical: 8),
        enter: slideInHorizontally { fromStart ? -$0 : $0 } + fadeIn(),
        exit: slideOutHorizontally { fromStart ? -$0 : $0 } + fadeOut(),
    ) { _ in
        Column(
            Modifier.empty
                .fillMaxHeight()
                .width(size.rawValue)
                .clip(shape)
                .hourGlass(
                    hazeState,
                    shape: shape,
                    tint: colors.tint(colors.isDark ? 0.16 : 0.3),
                    blurRadius: 12,
                    borderAlpha: 0.2,
                )
                .padding(24)
        ) {
            content()
        }
    }
}
