import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Stands in until the browser's own player is behind `VideoEngine`: every video fails to open, so the player shows that it can't play it.
private final class NoVideoEngine: VideoEngine {
    var positionMs: Int64 = 0
    var status = VideoStatus.idle
    var playWhenReady = false
    var tracks: [VideoEngineTrack] { [] }
    var subtitleText: String { "" }

    func open(_ source: VideoSource) {
        positionMs = source.startPositionMs
        status = .failed("playing in a browser is not built yet")
    }
    func play() {}
    func pause() {}
    func seek(toMs: Int64, exact: Bool) {}
    func setSpeed(_ speed: Float) {}
    func setMuted(_ muted: Bool) {}
    func setSessionGoesBack(_ on: Bool) {}
    func selectAudio(_ trackId: String) {}
    func selectSubtitle(_ trackId: String?) {}
    func release() {}
}

final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    func makeEngine(options: VideoEngineOptions) -> any VideoEngine { NoVideoEngine() }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory { remember { PlatformEngines() } }
