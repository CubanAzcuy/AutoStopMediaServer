import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The frame of a title's page: `content` fills the window as the page's glass source, clear of the insets at the sides, and Back stands
/// over it, as `TitleBack` has it for the form now: a phone's bar, or else the corner button (`cornerBack` false: in the TV style the
/// content has a Back of its own).
@Composable
func TitlePage(hazeState: HazeState, cornerBack: Bool = true, onBack: @escaping () -> Void, content: @escaping () -> Void) {
    let topBarScroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(Modifier.empty.fillMaxSize()) {
            Box(Modifier.empty.fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
                content()
            }
            TitleBack(hazeState: hazeState, pageHasBack: !cornerBack, onBack: onBack)
        }
    }
}
