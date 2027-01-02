import CoreBasics
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The seed of this launch: a new layout each time the app starts, the same on every screen.
private let launchSeed = Int32.random(in: Int32.min...Int32.max)

/// The seed the drawn background uses.
public let LocalBackgroundSeed = staticCompositionLocalOf { launchSeed }

/// The picture's sides in pixels: 1080p, as the Kotlin app draws it, turned on its side in a tall
/// window.
let sceneLongSide = 1920
let sceneShortSide = 1080
/// Line weights are in dp of a long side of this many, so they match a 1080p TV at any picture
/// size. The painters in Swift use it; Android's steps have it from `scenePaintLongSideDp`.
let sceneLongSideDp = CGFloat(scenePaintLongSideDp)

/// The generated pictures made last, one per seed, palette and way up, shared by every screen. Each
/// is drawn away from the main thread (about 250 ms on a SHIELD), with what glass needs of it; the
/// lists here are used on the main thread only.
public enum GeometricImages {
    /// About 8 MB each: the one showing and two more.
    private static let kept = 3
    private nonisolated(unsafe) static var made: [(key: Key, background: GlassBackground)] = []
    /// The pictures being drawn: a second ask waits for the same one.
    private nonisolated(unsafe) static var making: [Key: Task<Void, Never>] = [:]

    private struct Key: Hashable {
        let seed: Int32
        let palette: ScenePalette
        let tall: Bool
    }

    /// The picture if it has been drawn.
    static func ready(seed: Int32, palette: GeometricPalette, tall: Bool) -> ImageBitmap? {
        let key = Key(seed: seed, palette: palette.scenePalette, tall: tall)
        guard let index = made.firstIndex(where: { $0.key == key }) else { return nil }
        let found = made.remove(at: index)
        made.append(found)
        GlassBackground.keep(found.background)
        return found.background.image
    }

    /// The picture, drawn first if it has to be. Nil when it can't be drawn.
    @MainActor
    public static func image(seed: Int32, palette: GeometricPalette, tall: Bool) async
        -> ImageBitmap?
    {
        if let found = ready(seed: seed, palette: palette, tall: tall) { return found }
        let key = Key(seed: seed, palette: palette.scenePalette, tall: tall)
        let drawing = making[key] ?? Task { @MainActor in await draw(key) }
        making[key] = drawing
        await drawing.value
        return ready(seed: seed, palette: palette, tall: tall)
    }

    @MainActor
    private static func draw(_ key: Key) async {
        defer { making[key] = nil }
        let scene =
            await Task.detached { GeometricScene.generate(seed: key.seed, palette: key.palette) }
            .value
        guard
            let image = await paintedScene(
                scene,
                width: key.tall ? sceneShortSide : sceneLongSide,
                height: key.tall ? sceneLongSide : sceneShortSide,
            )
        else { return }
        made.append((key, await GlassBackground.prepare(image)))
        if made.count > kept { made.removeFirst() }
    }
}
