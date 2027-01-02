#if canImport(Darwin)
import CoreUILogic
import SwiftMultiplatform

/// `scene` drawn `width` by `height` pixels away from the main thread, with Apple's painter
/// (`apple/PlatformScene.swift`).
func paintedScene(_ scene: GeometricScene, width: Int, height: Int) async -> ImageBitmap? {
    await Task.detached(priority: .userInitiated) {
        geometricPicture(scene, width: width, height: height)
    }
    .value
}
#endif
