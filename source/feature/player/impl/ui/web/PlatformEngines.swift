import FeaturePlayerApi
import SwiftMultiplatformKeyValue
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideoBrowser

/// What the app keeps in the browser starts with this (see app/web/Storage.swift).
private let qualityKey = "gives.robert.hourglass.quality."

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
    @MainActor
    func decodesWell(codec: String, tenBit: Bool, width: Int, height: Int, bitrate: Int) async -> Bool {
        await BrowserMediaDriver.decodesWell(codec: codec, tenBit: tenBit, width: width, height: height, bitrate: bitrate)
    }
    func savedQuality(server: String) -> String? { BrowserKeyValueStore(prefix: qualityKey).string(forKey: server) }
    func saveQuality(_ code: String, server: String) { BrowserKeyValueStore(prefix: qualityKey).set(code, forKey: server) }
    var unansweredText: String { "The server didn't answer. Check that it is running and lets this web page in." }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
