import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The round glass Back button of a TV-style screen worked by touch or a mouse. With a remote it isn't there at all, so the focus order is
/// the screen's own.
@Composable
public func GlassBackButton(hazeState: HazeState, onClick: @escaping () -> Void, modifier: Modifier = .empty) {
    if showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current) {
        let ink = LocalGlassColors.current.onGlass
        CircleGlassButton(label: "Back", hazeState: hazeState, onClick: onClick, modifier: modifier) {
            BackIcon(color: ink)
        }
    }
}

/// `GlassBackButton` at the window's top left, where the one in a top bar stands, for a screen without a bar. Put it over the content.
@Composable
public func CornerBackButton(hazeState: HazeState, onClick: @escaping () -> Void, modifier: Modifier = .empty) {
    let side = screenSidePadding()
    if let line = windowButtonsLine() {
        // On the line of a Mac window's buttons, and right of them.
        Box(modifier.padding(start: max(side, windowButtonsInset().leading)).height(line), contentAlignment: .centerStart) {
            GlassBackButton(hazeState: hazeState, onClick: onClick)
        }
    } else {
        GlassBackButton(hazeState: hazeState, onClick: onClick, modifier: modifier
            .windowInsetsPadding(.statusBars)
            .padding(start: side, top: TopAppBarDefaults.topPadding + 6))
    }
}
