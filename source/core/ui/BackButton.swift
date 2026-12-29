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
    let windowTop = windowButtonsInset().top
    GlassBackButton(hazeState: hazeState, onClick: onClick, modifier: modifier
        .windowInsetsPadding(.statusBars)
        .windowInsetsPadding(WindowInsets(top: windowTop))
        .padding(start: side, top: TopAppBarDefaults.topPadding + 6))
}
