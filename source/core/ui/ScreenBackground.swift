import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The blur source of the app's one background (`BackdropBackground` at the root), for the glass on
/// every screen. The root provides it.
public let LocalHazeState = compositionLocalOf { HazeState() }
