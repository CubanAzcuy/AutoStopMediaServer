import CoreNavigation
import CoreUI
import FeatureServerAddApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Where the add-server screen goes until `FeatureServerAddImpl` has it. Then delete this file, and in `App.swift` open
/// `ServerAddRoute` for `ServerAdd`.
@Composable
func ServerAddStandIn(key: ServerAdd, navigator: any Navigator) {
    let hazeState = LocalHazeState.current
    let typography = LocalAppTypography.current
    let ink = LocalGlassColors.current.onGlass
    let back = remember { FocusRequester() }

    LaunchedEffect(true) { _ in _ = await back.requestWhenReady() }

    Box(Modifier.empty.fillMaxSize().safeDrawingPadding().padding(screenSidePadding()), contentAlignment: .center) {
        HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.widthIn(max: 420).fillMaxWidth(), spacing: 14) {
            BasicText("Add a server: coming", style: typography.titleLarge.copy(color: ink))
            if let baseUrl = key.baseUrl {
                BasicText(baseUrl, style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.75)))
            }
            HourGlassButton("Back", hazeState: hazeState, onClick: { navigator.back() },
                            modifier: Modifier.empty.focusRequester(back).heightIn(min: 48))
        }
    }
}
