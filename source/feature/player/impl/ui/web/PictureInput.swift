import CoreUI
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// Two clicks closer together than this are a double click.
private let doubleClickMs: Int64 = 300

/// What a pointer on the picture does. A mouse: moving shows the controls until it rests, a click
/// pauses or plays, a double click is full screen. A finger: a tap shows the controls, and another
/// hides them.
@Composable
func PictureInput(_ engine: any VideoEngine, shown: Bool, send: @escaping (PlayerEvent) -> Void) {
    let player = (engine as? LibraryVideoEngine)?.player
    let wasShown = rememberUpdatedState(shown)
    let sent = rememberUpdatedState(send)
    // Read through this: only a change of what the mouse is doing is of interest, not the rest of
    // the player's state.
    let pointer = remember(ObjectIdentifier(engine)) {
        derivedStateOf { player?.snapshot.value.pointer ?? .none }
    }
    .value
    LaunchedEffect(pointer) { _ in
        sent.value(.pointer(pointer == .moving ? .moving : pointer == .still ? .still : .gone))
    }
    Box(
        Modifier.empty.fillMaxSize()
            .pointerInput(ObjectIdentifier(engine)) { scope in
                var clickedAt = Int64.min / 2
                try await scope.awaitEachGesture { gesture in
                    let down = try await gesture.awaitFirstDown()
                    var up: PointerInputChange?
                    while up == nil {
                        up = try await gesture.awaitPointerEvent().changes
                            .first { $0.id == down.id && !$0.pressed }
                    }
                    guard let up, !up.isConsumed,
                        abs(up.position.x - down.position.x) + abs(up.position.y - down.position.y)
                            <= gesture.viewConfiguration.touchSlop
                    else { return }
                    guard down.type == .mouse else {
                        sent.value(wasShown.value ? .hideControls : .showControls(.all))
                        let value =
                        return value
                    }
                    let double = up.uptimeMillis - clickedAt < doubleClickMs
                    clickedAt = double ? Int64.min / 2 : up.uptimeMillis
                    // The second click of two takes back what the first did.
                    sent.value(.playPause)
                    sent.value(.showControls(.all))
                    if double, let player {
                        player.setFullScreen(!player.snapshot.value.isFullScreen)
                    }
                }
            }
    ) {}
}
