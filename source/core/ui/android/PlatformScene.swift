import CoreUILogic
import SwiftMultiplatform

// The drawn scene as a picture, painted by `ScenePainter.java` (in the Android app) on its own
// thread: on a SHIELD it takes about 250 ms, and the library's canvas into a picture only works on
// the main thread.

private let painterClass = "gives.robert.hourglass.ScenePainter"

/// `scene` drawn `width` by `height` pixels; nil when it couldn't be drawn.
@MainActor
func paintedScene(_ scene: GeometricScene, width: Int, height: Int) async -> ImageBitmap? {
    let script =
        await Task.detached(priority: .userInitiated) {
            scene.paintScript(width: width, height: height)
        }
        .value
    return await withCheckedContinuation { waiting in
        let done = JavaObject.listener("java.util.function.Consumer") { method, arguments in
            if method == "accept" {
                waiting.resume(returning: arguments.first?.object?.asImageBitmap())
            }
            return nil
        }
        guard let done else { return waiting.resume(returning: nil) }
        JavaObject.call(
            painterClass,
            "paint",
            .string(script),
            .int(Int32(width)),
            .int(Int32(height)),
            .object(done),
        )
    }
}
