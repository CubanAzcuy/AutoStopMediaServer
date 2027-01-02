#if os(Linux)
import FeaturePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo
import SwiftMultiplatformVideoMpv

/// libmpv.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        LibraryVideoEngine(
            MpvPlayerEngine(
                options: PlayerOptions(
                    mediaSession: options.mediaSession,
                    sessionGoesBack: options.sessionGoesBack,
                )
            )
        )
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
#endif
