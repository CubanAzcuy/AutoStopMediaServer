import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The attributions in the phone style: under a bar with Back.
@Composable
func AttributionsPagePhone(
    _ tabs: [Toggle],
    credits: [Credit],
    hazeState: HazeState,
    onTab: @escaping (Int) -> Void,
    onBack: @escaping () -> Void,
) {
    ProvideTopBarScroll {
        Box(Modifier.empty.fillMaxSize()) {
            AttributionsContent(
                tabs,
                credits: credits,
                top: glassTopBarHeight(),
                hazeState: hazeState,
                onTab: onTab,
            )
            GlassTopBar(
                "Attributions",
                hazeState: hazeState,
                modifier: Modifier.empty.align(.topCenter),
                start: {
                    TopBarBackButton(hazeState: hazeState, onClick: onBack)
                },
            )
        }
    }
}
