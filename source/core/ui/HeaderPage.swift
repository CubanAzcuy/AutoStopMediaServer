import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A page under a `ScreenHeader` that scrolls as a whole, header included, under a `BackBar`. TV:
/// at the start, as the Kotlin screens. Elsewhere a column of `columnWidth` in the middle.
/// `inPhoneStyle`: Back also in the phone style, for a page with no phone version.
@Composable
public func HeaderPage(
    _ title: String,
    hint: String?,
    columnWidth: CGFloat,
    hazeState: HazeState,
    onBack: (() -> Void)?,
    modifier: Modifier = .empty,
    inPhoneStyle: Bool = false,
    content: @escaping () -> Void,
) {
    let television = LocalDeviceKind.current == .tv
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let column =
        television
        ? Modifier.empty : Modifier.empty.widthIn(max: columnWidth + side * 2).fillMaxWidth()
    let alignment: Alignment = television ? .topStart : .topCenter
    // With a bar the page scrolls under it, up to the window's top; without one it stops below the
    // status bar.
    let page =
        onBack == nil
        ? Modifier.empty.fillMaxSize().safeDrawingPadding().verticalScroll(scroll)
        : Modifier.empty.fillMaxSize().verticalScroll(scroll).safeDrawingPadding()
    BackPage(
        hazeState: hazeState,
        onBack: onBack,
        modifier: modifier,
        inPhoneStyle: inPhoneStyle,
    ) {
        TopBarFollowsColumn(scroll)
        Box(page, contentAlignment: alignment) {
            Column(column, spacing: 24) {
                ScreenHeader(
                    title,
                    hint: hint,
                    back: { if onBack != nil { BackButtonRoom(inPhoneStyle: inPhoneStyle) } },
                )
                content()
            }
        }
    }
}
