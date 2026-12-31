import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A demo's page in the phone style: the hint and the content under a bar with the title and Back.
@Composable
func DemoPageBodyPhone(_ demo: Demo, hazeState: HazeState, onBack: @escaping () -> Void, spacing: CGFloat,
                           overlay: @escaping () -> Void, content: @escaping () -> Void) {
    let side = screenSidePadding()
    let scroll = rememberScrollState()
    let ink = onBackgroundColor()
    Box(Modifier.empty.fillMaxSize()) {
        Column(Modifier.empty
            .fillMaxSize()
            .verticalScroll(scroll)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            .padding(start: side, top: glassTopBarHeight(), end: side, bottom: 16), spacing: spacing, horizontalAlignment: .center) {
            BasicText(demo.hint, modifier: Modifier.empty.fillMaxWidth(),
                      style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
            content()
        }
        overlay()
        GlassTopBar(demo.title, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), start: {
            HourGlassButton("Back", hazeState: hazeState, onClick: onBack)
        })
    }
}
