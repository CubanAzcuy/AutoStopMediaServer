import CoreUI
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Full screen and volume buttons in the player. None here: the system has its own.
@Composable
func ScreenAndSound(
    _ engine: any VideoEngine,
    hazeState: HazeState,
    onUse: @escaping () -> Void,
    modifier: Modifier = .empty,
) {}
