import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The loading board's look for the whole app, to be picked in Settings. `LoadingBoard` uses it
/// unless it's given a style.
public let LocalBoardStyle = compositionLocalOf { BoardStyle.flap }
