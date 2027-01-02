import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A browser: a plain ring in the middle of the picture, which the player's script turns (see video.js), so that it goes on
/// turning however busy this page is.
let playbackSpinner = true

/// While the title and its streams are asked for: the same ring, before there is a video.
@Composable
func PlaybackStarting(_ message: LoadingMessage, hazeState: HazeState) {
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        CircularProgressIndicator(modifier: Modifier.empty.size(48), color: Color(0xFFFF_FFFF))
    }
}
