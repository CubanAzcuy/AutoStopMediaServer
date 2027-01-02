import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The frame of a title's page: `content` fills the window as the page's glass source, clear of the
/// insets at the sides, and Back stands over it, as `TitleBack` has it for the form now: a phone's
/// bar, or else a `BackBar`, whose glass comes as the content's list goes under it. `backFirst`:
/// Back is before the content in the focus order (not for a phone's bar). `title`: the title's
/// name, which the bar shows once `TitleArt` has scrolled under it.
@Composable
func TitlePage(
    hazeState: HazeState,
    title: String?,
    modifier: Modifier = .empty,
    backFirst: Bool = false,
    onBack: @escaping () -> Void,
    content: @escaping () -> Void,
) {
    let topBarScroll = remember { TopBarScroll() }
    SideEffect { topBarScroll.pageTitle = title }
    CompositionLocalProvider(LocalTopBarScroll.provides(topBarScroll)) {
        Box(modifier.fillMaxSize()) {
            TitleBack(
                hazeState: hazeState,
                beforeContent: true,
                backFirst: backFirst,
                onBack: onBack,
            )
            Box(
                Modifier.empty.fillMaxSize()
                    .glassSource(hazeState, zIndex: 1)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
            ) {
                content()
            }
            TitleBack(
                hazeState: hazeState,
                beforeContent: false,
                backFirst: backFirst,
                onBack: onBack,
            )
        }
    }
}
