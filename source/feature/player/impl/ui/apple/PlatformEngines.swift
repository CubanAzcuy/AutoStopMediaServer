#if canImport(UIKit)
import FeaturePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// AetherEngine on iPhone, iPad and Apple TV; AVPlayer on the Mac.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    /// The library draws no subtitle pictures here.
    var drawsPictureSubtitles: Bool { false }

    func makeEngine(options asked: VideoEngineOptions) -> any VideoEngine {
        let options = PlayerOptions(mediaSession: asked.mediaSession, sessionGoesBack: asked.sessionGoesBack)
        #if targetEnvironment(macCatalyst)
        return LibraryVideoEngine(AVPlayerEngine(options: options))
        #else
        return LibraryVideoEngine(AetherPlayerEngine(options: options))
        #endif
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
#endif
