import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What a pointer on the picture does: a tap shows the controls, and another hides them.
@Composable
func PictureInput(_ engine: any VideoEngine, shown: Bool, send: @escaping (PlayerEvent) -> Void) {
    TapToShowControls(shown: shown, onTap: { send($0 ? .hideControls : .showControls(.all)) })
}
