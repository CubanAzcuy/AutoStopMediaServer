import FeaturePlayerApi
import SwiftMultiplatformKeyValue
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideoBrowser

/// What the app keeps in the browser starts with this (see app/web/Storage.swift).
private let qualityKey = "gives.robert.hourglass.quality."

/// The browser's player: a video element, with hls.js for the server's stream.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        let asked = PlayerOptions(
            mediaSession: options.mediaSession,
            sessionGoesBack: options.sessionGoesBack,
        )
        return LibraryVideoEngine(WebVideoPlayer(driver: BrowserMediaDriver(), options: asked))
    }
    /// A video element shows no picture subtitles of a file; the page draws a PGS file's own. The
    /// server puts the other kinds into the video.
    var drawsPictureSubtitles: Bool { false }
    var drawsPgsFiles: Bool { true }
    /// A video element sends no login with a file.
    var sendsLoginWithFiles: Bool { false }
    /// Few browsers let a page pick among a file's sound tracks, and the player doesn't.
    var switchesFileSound: Bool { false }
    /// A page in a covered or minimised window, or in another tab, is hidden; it goes on playing,
    /// as a browser's video does.
    var keepsPlayingWhileHidden: Bool { true }
    func savedQuality(server: String) -> String? {
        BrowserKeyValueStore(prefix: qualityKey).string(forKey: server)
    }
    func saveQuality(_ code: String, server: String) {
        BrowserKeyValueStore(prefix: qualityKey).set(code, forKey: server)
    }
    /// A browser doesn't say whether the server was away or refused to talk to this page.
    var unansweredText: String {
        "The server didn't answer. Check that it is running and lets this web page in."
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
