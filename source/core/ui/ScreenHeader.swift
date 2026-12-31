import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A screen title with an optional smaller `hint` under it, at the top left. `top`: the space above it (less for a screen that needs the
/// height). `back` is a `GlassBackButton` over the title, for a screen that can be left.
@Composable
public func ScreenHeader(_ title: String, modifier: Modifier = .empty, hint: String? = nil, top: CGFloat? = nil,
                         back: @escaping () -> Void = {}) {
    // On the background itself, not on glass: black on a light picture, white on a dark one.
    let color = onBackgroundColor()
    let typography = LocalAppTypography.current
    let side = screenSidePadding()
    let above = screenHeaderAbove(top)
    let line = windowButtonsLine()
    let start = screenHeaderStart()
    Column(modifier.padding(start: start, top: line == nil ? above : 0, end: side), spacing: 4) {
        // On a Mac, Back stands on the line of the window's buttons; what is asked for above that line comes after it.
        HeaderBackSlot(columnStart: start, content: back)
        if let line, above > line { Spacer(Modifier.empty.height(above - line)) }
        BasicText(title, style: typography.headlineMedium.copy(color: color))
        if let hint {
            BasicText(hint, style: typography.bodyMedium.copy(color: color.copy(alpha: 0.75)))
        }
    }
}

/// `ScreenHeader`'s Back for a page that scrolls the header: it stays where it is at rest, over the page. Put it over the content in a box
/// laid out as the header's column, and give the header `BackButtonRoom`. `top`: the header's.
@Composable
public func PinnedHeaderBack(hazeState: HazeState, onClick: @escaping () -> Void, top: CGFloat? = nil) {
    let start = screenHeaderStart()
    let above = screenHeaderAbove(top)
    Box(Modifier.empty.padding(start: start, top: windowButtonsLine() == nil ? above : 0)) {
        HeaderBackSlot(columnStart: start) { GlassBackButton(hazeState: hazeState, onClick: onClick) }
    }
}

/// The space above a header, from the window's top.
@Composable
private func screenHeaderAbove(_ top: CGFloat?) -> CGFloat {
    let usual: CGFloat = LocalDeviceKind.current == .tv ? 72 : LocalWindowClass.current == .compact ? 16 : 24
    // Below a Mac window's buttons, which stand over the top left.
    return max(top ?? usual, windowButtonsInset().top)
}

/// The space at a header's left.
@Composable
private func screenHeaderStart() -> CGFloat {
    let side = screenSidePadding()
    // TV: as far in again as the safe margin, as in the Kotlin app.
    return LocalDeviceKind.current == .tv ? 96 : side
}
