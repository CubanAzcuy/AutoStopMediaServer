#if canImport(UIKit)
import FeaturePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// AetherEngine on iPhone, iPad, Apple TV and the Mac.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    /// AetherEngine hands subtitle pictures over and the library draws them.
    var drawsPictureSubtitles: Bool { true }
    #if targetEnvironment(macCatalyst)
    /// A Mac window behind others or in the Dock keeps playing; an iPhone, iPad or Apple TV sent to
    /// the background closes the player.
    var keepsPlayingWhileHidden: Bool { true }
    #endif

    func makeEngine(options asked: VideoEngineOptions) -> any VideoEngine {
        let options = PlayerOptions(
            mediaSession: asked.mediaSession,
            sessionGoesBack: asked.sessionGoesBack,
        )
        return LibraryVideoEngine(AetherPlayerEngine(options: options))
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
#endif
