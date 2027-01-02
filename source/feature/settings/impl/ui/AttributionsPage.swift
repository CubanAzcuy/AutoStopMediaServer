import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The attributions under the top bar: the TV style, and what every form without its own version
/// draws.
@Composable
func AttributionsPage(
    _ tabs: [Toggle],
    credits: [Credit],
    hazeState: HazeState,
    onTab: @escaping (Int) -> Void,
    onBack: @escaping () -> Void,
) {
    Scaffold(topBar: {
        CoreUI.TopAppBar(
            title: { AttributionsTitle() },
            navigationIcon: {
                GlassBackButton(hazeState: hazeState, onClick: onBack)
            },
        )
    }) { insets in
        AttributionsContent(
            tabs,
            credits: credits,
            top: insets.top,
            hazeState: hazeState,
            onTab: onTab,
        )
    }
}

@Composable
private func AttributionsTitle() {
    BasicText(
        "Attributions",
        style: LocalAppTypography.current.titleLarge.copy(color: LocalGlassColors.current.onGlass),
    )
}
