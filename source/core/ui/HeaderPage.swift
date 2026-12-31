import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A page under a `ScreenHeader` that scrolls as a whole, header included, while its Back stays at the top with `content` passing under
/// it. TV: at the start, as the Kotlin screens. Elsewhere a column of `columnWidth` in the middle.
@Composable
public func HeaderPage(_ title: String, hint: String?, columnWidth: CGFloat, hazeState: HazeState, onBack: (() -> Void)?,
                       content: @escaping () -> Void) {
    let television = LocalDeviceKind.current == .tv
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let column = television ? Modifier.empty : Modifier.empty.widthIn(max: columnWidth + side * 2).fillMaxWidth()
    let alignment: Alignment = television ? .topStart : .topCenter
    Box(Modifier.empty.fillMaxSize()) {
        // Composed first, so it stays first in the focus order; drawn last, so it is over the page.
        if let onBack {
            Box(Modifier.empty.zIndex(1).fillMaxSize().safeDrawingPadding(), contentAlignment: alignment) {
                Box(column) { PinnedHeaderBack(hazeState: hazeState, onClick: onBack) }
            }
        }
        // What Back's glass blurs.
        Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1).safeDrawingPadding().verticalScroll(scroll),
            contentAlignment: alignment) {
            Column(column, spacing: 24) {
                ScreenHeader(title, hint: hint, back: { if onBack != nil { BackButtonRoom() } })
                content()
            }
        }
    }
}
