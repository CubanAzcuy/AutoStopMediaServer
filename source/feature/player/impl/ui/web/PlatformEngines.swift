import FeaturePlayerApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideoBrowser

/// The browser's player: a video element, with hls.js for the server's stream.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        let asked = PlayerOptions(mediaSession: options.mediaSession, sessionGoesBack: options.sessionGoesBack)
        return LibraryVideoEngine(WebVideoPlayer(driver: BrowserMediaDriver(), options: asked))
    }
    /// The server puts picture subtitles into the video.
    var drawsPictureSubtitles: Bool { false }
    /// A video element sends no login with a file.
    var playsFiles: Bool { false }
    /// A browser doesn't say whether the server was away or refused to talk to this page.
    var unansweredText: String { "The server didn't answer. Check that it is running and lets this web page in." }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
