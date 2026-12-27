import CoreUILogic
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The seed of this launch: a new layout each time the app starts, the same on every screen.
private let launchSeed = Int32.random(in: Int32.min...Int32.max)

/// The seed the drawn background uses.
public let LocalBackgroundSeed = staticCompositionLocalOf { launchSeed }

/// The picture's sides in pixels: 1080p, as the Kotlin app draws it, turned on its side in a tall window.
let sceneLongSide = 1920
let sceneShortSide = 1080
/// Line weights are in dp of a long side of this many, so they match a 1080p TV at any picture size.
let sceneLongSideDp: CGFloat = 1440

/// The generated pictures made last, one per seed, palette and way up, shared by every screen. Used on the main thread.
public enum GeometricImages {
    /// About 8 MB each: the one showing and two more.
    private static let kept = 3
    private nonisolated(unsafe) static var made: [(key: Key, image: ImageBitmap)] = []

    private struct Key: Equatable {
        let seed: Int32
        let palette: ScenePalette
        let tall: Bool
    }

    public static func image(seed: Int32, palette: GeometricPalette, tall: Bool) -> ImageBitmap? {
        let key = Key(seed: seed, palette: palette.scenePalette, tall: tall)
        if let index = made.firstIndex(where: { $0.key == key }) {
            let found = made.remove(at: index)
            made.append(found)
            return found.image
        }
        let scene = GeometricScene.generate(seed: seed, palette: key.palette)
        guard let image = geometricPicture(scene, width: tall ? sceneShortSide : sceneLongSide, height: tall ? sceneLongSide : sceneShortSide)
        else { return nil }
        made.append((key, image))
        if made.count > kept { made.removeFirst() }
        return image
    }
}
