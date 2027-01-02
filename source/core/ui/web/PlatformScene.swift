import CoreUILogic
import SwiftMultiplatform

/// A browser can't draw into a picture of the app's: nil, and the scene is drawn where it is shown,
/// when the web UI has a canvas.
@MainActor
func paintedScene(_ scene: GeometricScene, width: Int, height: Int) async -> ImageBitmap? { nil }
