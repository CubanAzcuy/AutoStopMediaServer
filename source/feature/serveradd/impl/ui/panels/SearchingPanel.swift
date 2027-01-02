import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Looking for servers: the departure board, glass, in the server's colour.
@Composable
func SearchingPanel(message: LoadingMessage, hazeState: HazeState) {
    // The lines come in a new order each time, so a search does not always open with the same one.
    let phrases = remember(message) { message.phrases.shuffled() }
    LoadingBoard(
        destination: message.destination,
        phrases: phrases,
        accent: message.accent.color,
        frame: .glass,
        hazeState: hazeState,
    )
}
