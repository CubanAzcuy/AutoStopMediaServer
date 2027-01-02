import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let intro = "Art and open-source software used by this app, with their licenses."

/// The intro, the two tabs and the picked tab's credits, `top` under the screen's bar: every form's
/// content.
@Composable
func AttributionsContent(
    _ tabs: [Toggle],
    credits: [Credit],
    top: CGFloat,
    hazeState: HazeState,
    onTab: @escaping (Int) -> Void,
) {
    let side = screenSidePadding()
    let ink = LocalGlassColors.current.onGlass
    let selected = tabs.first(where: \.selected)?.key ?? 0
    Column(
        Modifier.empty
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.bottom))
            .padding(start: side, top: top, end: side, bottom: 12),
        spacing: 16,
    ) {
        BasicText(
            intro,
            style: LocalAppTypography.current.bodyMedium.copy(color: ink.copy(alpha: 0.75)),
        )
        PlatformSegmented(
            tabs.map(\.label),
            selected: tabs.firstIndex(where: \.selected) ?? 0,
            onSelect: { onTab(tabs[$0].key) },
            requestInitialFocus: true,
        ) { placed in
            ToggleGroup(
                tabs,
                hazeState: hazeState,
                onClick: { onTab($0.key) },
                modifier: placed,
                requestInitialFocus: true,
            )
        }
        // Keyed on the tab, so switching tabs starts the list and the text at the top.
        key(selected) {
            Box(Modifier.empty.fillMaxWidth().weight(1)) {
                CreditPane(credits, hazeState: hazeState)
            }
        }
    }
}
