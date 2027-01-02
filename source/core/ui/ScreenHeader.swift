import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A screen title with an optional smaller `hint` under it, at the top left. `top`: the space above
/// it (less for a screen that needs the height). Under a bar, the bar shows the title once it has
/// scrolled under it. `back`: for a screen that can be left, the room over the title for its Back
/// (`BackButtonRoom`).
@Composable
public func ScreenHeader(
    _ title: String,
    modifier: Modifier = .empty,
    hint: String? = nil,
    top: CGFloat? = nil,
    back: @escaping () -> Void = {},
) {
    // On the background itself, not on glass: black on a light picture, white on a dark one.
    let color = onBackgroundColor()
    let typography = LocalAppTypography.current
    let television = LocalDeviceKind.current == .tv
    let side = screenSidePadding()
    // Below a Mac window's buttons, which stand over the top left.
    let above: CGFloat = max(
        top ?? (television ? 72 : LocalWindowClass.current == .compact ? 16 : 24),
        windowButtonsInset().top,
    )
    // TV: as far in again as the safe margin, as in the Kotlin app.
    let line = windowButtonsLine()
    let start: CGFloat = television ? 96 : side
    let scroll = LocalTopBarScroll.current
    SideEffect { scroll?.pageTitle = title }
    Column(modifier.padding(start: start, top: line == nil ? above : 0, end: side), spacing: 4) {
        // On a Mac, Back stands on the line of the window's buttons; what is asked for above that
        // line comes after it.
        HeaderBackSlot(columnStart: start, content: back)
        if let line, above > line { Spacer(Modifier.empty.height(above - line)) }
        BasicText(
            title,
            modifier: Modifier.empty.topBarTitleSource(scroll),
            style: typography.headlineMedium.copy(color: color),
        )
        if let hint {
            BasicText(hint, style: typography.bodyMedium.copy(color: color.copy(alpha: 0.75)))
        }
    }
}
