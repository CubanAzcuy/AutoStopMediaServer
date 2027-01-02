import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The video's waits are shown by the departure board.
let playbackSpinner = false

/// While the title and its streams are asked for.
@Composable
func PlaybackStarting(_ message: LoadingMessage, hazeState: HazeState) {
    ScreenLoading(message, hazeState: hazeState)
}
