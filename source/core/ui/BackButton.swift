import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The height of `GlassBackButton`: the library's round button, at its own size.
private let backButtonSize: CGFloat = 40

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

/// The room `GlassBackButton` takes, left empty in a header that scrolls while the button itself stays over the page. Nothing where the
/// button isn't shown.
@Composable
public func BackButtonRoom() {
    if showsBackButton(layout: LocalLayoutStyle.current, input: LocalInputStyle.current) {
        Spacer(Modifier.empty.size(backButtonSize))
    }
}

/// The place of the Back button that is first in a header's column. On a Mac it stands on the line of the window's buttons and right of
/// them: the column must begin at the window's top then, `columnStart` from its left edge. Elsewhere the button stands as it is.
@Composable
public func HeaderBackSlot(columnStart: CGFloat, content: @escaping () -> Void) {
    if let line = windowButtonsLine() {
        Box(Modifier.empty.padding(start: max(windowButtonsInset().leading - columnStart, 0)).height(line), contentAlignment: .centerStart) {
            content()
        }
    } else {
        content()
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
            .windowInsetsPadding(WindowInsets(top: windowButtonsInset().top))
            .padding(start: side, top: TopAppBarDefaults.topPadding + 6))
    }
}
