import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The frame of a title's page: `content` fills the window as the page's glass source, clear of the insets at the sides, and Back stands
/// over it: a phone's bar, or else the corner button. `headerBack` is drawn in the corner button's stead, for content with a header that
/// leaves its own place for Back.
@Composable
func TitlePage(hazeState: HazeState, headerBack: (() -> Void)? = nil, onBack: @escaping () -> Void, content: @escaping () -> Void) {
    let phone = LocalLayoutStyle.current == .phone
    let topBarScroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(Modifier.empty.fillMaxSize()) {
            // Composed first, so it stays first in the focus order; drawn last, so it is over the page.
            if !phone, let headerBack {
                Box(Modifier.empty.zIndex(1)) { headerBack() }
            }
            Box(Modifier.empty.fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
                content()
            }
            if phone {
                PhoneBackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.align(.topCenter))
            } else if headerBack == nil {
                CornerBackButton(hazeState: hazeState, onClick: onBack)
            }
        }
    }
}
