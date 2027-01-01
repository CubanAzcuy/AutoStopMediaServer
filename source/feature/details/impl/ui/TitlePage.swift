import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The frame of a title's page: `content` fills the window as the page's glass source, clear of the insets at the sides, and Back stands
/// over it: a phone's bar, or else a `BackBar`, whose glass comes as the content's list goes under it. `backFirst`: Back is before the
/// content in the focus order.
@Composable
func TitlePage(hazeState: HazeState, backFirst: Bool = false, onBack: @escaping () -> Void, content: @escaping () -> Void) {
    let phone = LocalLayoutStyle.current == .phone
    let topBarScroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(Modifier.empty.fillMaxSize()) {
            if !phone && backFirst {
                BackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.zIndex(1))
            }
            Box(Modifier.empty.fillMaxSize()
                .glassSource(hazeState, zIndex: 1)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))) {
                content()
            }
            if phone {
                PhoneBackBar(hazeState: hazeState, onBack: onBack, modifier: Modifier.empty.align(.topCenter))
            } else if !backFirst {
                BackBar(hazeState: hazeState, onBack: onBack)
            }
        }
    }
}
