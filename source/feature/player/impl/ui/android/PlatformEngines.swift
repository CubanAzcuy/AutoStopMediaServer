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

    func makeEngine(mediaSession: Bool) -> any VideoEngine {
        LibraryVideoEngine(ExoPlayerEngine(context: context, options: PlayerOptions(mediaSession: mediaSession)))
    }
}

@Composable
func rememberPlatformEngines() -> any VideoEngineFactory {
    let context = LocalContext.current
    return remember { PlatformEngines(context: context) }
}
#endif
