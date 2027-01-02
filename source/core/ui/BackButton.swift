import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The height of `GlassBackButton`: the library's round button, at its own size.
private let backButtonSize: CGFloat = 40

/// The round glass Back button of a TV-style screen worked by touch or a mouse. With a remote it
/// isn't there at all, so the focus order is the screen's own. `inPhoneStyle`: also in the phone
/// style, for a screen that has no phone bar.
@Composable
public func GlassBackButton(
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    inPhoneStyle: Bool = false,
) {
    if backButtonShown(inPhoneStyle: inPhoneStyle) {
        let ink = LocalGlassColors.current.onGlass
        HourGlassCircleButton(
            label: "Back",
            hazeState: hazeState,
            onClick: onClick,
            modifier: modifier,
        ) {
            BackIcon(color: ink)
        }
    }
}

/// Back in a `GlassTopBar`: on a Mac the app's round button, as in a wide window; elsewhere a
/// button that says it.
@Composable
public func TopBarBackButton(
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    if windowButtonsLine() != nil {
        GlassBackButton(hazeState: hazeState, onClick: onClick, modifier: modifier)
    } else {
        HourGlassButton("Back", hazeState: hazeState, onClick: onClick, modifier: modifier)
    }
}

/// Whether `GlassBackButton` is there.
@Composable
func backButtonShown(inPhoneStyle: Bool) -> Bool {
    let layout = LocalLayoutStyle.current
    let input = LocalInputStyle.current
    return showsBackButton(
        layout: inPhoneStyle ? .tv : layout,
        input: input,
        onButtonsLine: windowButtonsLine() != nil,
    )
}

/// The room `GlassBackButton` takes, left empty in a header under a `BackBar`. Nothing where the
/// button isn't shown.
@Composable
public func BackButtonRoom(modifier: Modifier = .empty, inPhoneStyle: Bool = false) {
    if backButtonShown(inPhoneStyle: inPhoneStyle) {
        Spacer(modifier.size(platformCircleButtonSize() ?? backButtonSize))
    }
}

/// The place of the Back button that is first in a header's column. On a Mac it stands on the line
/// of the window's buttons and right of them: the column must begin at the window's top then,
/// `columnStart` from its left edge. Elsewhere the button stands as it is.
/// composelint:ignore ModifierMissing - a slot for its content
@Composable
public func HeaderBackSlot(columnStart: CGFloat, content: @escaping () -> Void) {
    if let line = windowButtonsLine() {
        Box(
            Modifier.empty.padding(start: max(windowButtonsInset().leading - columnStart, 0))
                .height(line),
            contentAlignment: .centerStart,
        ) {
            content()
        }
    } else {
        content()
    }
}

/// `GlassBackButton` at the one place every screen has it: that of a top bar's navigation icon. On
/// a Mac, on the line of the window's buttons and right of them. Put it over the content.
@Composable
public func CornerBackButton(
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    inPhoneStyle: Bool = false,
) {
    BarFrame(modifier: modifier) {
        GlassBackButton(
            hazeState: hazeState,
            onClick: onClick,
            modifier: Modifier.empty.align(.centerStart),
            inPhoneStyle: inPhoneStyle,
        )
    }
}
