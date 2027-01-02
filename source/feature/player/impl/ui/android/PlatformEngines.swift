#if os(Android)
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformFoundation
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// Media3 needs the activity it plays in.
final class PlatformEngines: VideoEngineFactory, @unchecked Sendable {
    private let context: JavaObject

    init(context: JavaObject) { self.context = context }

    /// Buffers as the Kotlin app sets them.
    func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        let memory = DeviceMedia(context: context).appMemoryMB
        let player = PlayerOptions(
            mediaSession: options.mediaSession,
            bufferBytes: videoBufferBytes(appMemoryMB: memory),
            backBufferMs: videoBackBufferMs,
            sessionGoesBack: options.sessionGoesBack,
        )
        return LibraryVideoEngine(ExoPlayerEngine(context: context, options: player))
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory {
    let context = LocalContext.current
    return remember { PlatformEngines(context: context) }
}
#endif
