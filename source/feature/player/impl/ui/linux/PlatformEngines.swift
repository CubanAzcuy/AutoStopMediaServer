#if os(Linux)
import FeaturePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// libmpv.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    func makeEngine(mediaSession: Bool) -> any VideoEngine {
        LibraryVideoEngine(MpvEngine(options: PlayerOptions(mediaSession: mediaSession)))
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
#endif
