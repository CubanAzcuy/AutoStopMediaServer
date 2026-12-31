import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The frame of a title's page: `content` fills the window as the page's glass source, clear of the insets at the sides, and Back stands
/// over it: a phone's bar, or else the corner button (`cornerBack` false: the content has a Back of its own).
@Composable
func TitlePage(hazeState: HazeState, cornerBack: Bool = true, onBack: @escaping () -> Void, content: @escaping () -> Void) {
    let phone = LocalLayoutStyle.current == .phone
    let topBarScroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(Modifier.empty.fillMaxSize()) {
            Box(Modifier.empty.fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
                content()
            }
            if phone {
                PhoneBackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.align(.topCenter))
            } else if cornerBack {
                CornerBackButton(hazeState: hazeState, onClick: onBack)
            }
        }
    }
}
