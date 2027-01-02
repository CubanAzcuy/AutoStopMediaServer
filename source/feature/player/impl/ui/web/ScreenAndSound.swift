// swiftlint:disable line_length - SVG path data, kept as one string each
import CoreUI
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideoBrowser

private let speakerData =
    "M3,9v6h4l5,5L12,4L7,9L3,9zM16.5,12c0,-1.77 -1.02,-3.29 -2.5,-4.03v8.05c1.48,-0.73 2.5,-2.25 2.5,-4.02zM14,3.23v2.06c2.89,0.86 5,3.54 5,6.71s-2.11,5.85 -5,6.71v2.06c4.01,-0.91 7,-4.49 7,-8.77s-2.99,-7.86 -7,-8.77z"
private let mutedData =
    "M16.5,12c0,-1.77 -1.02,-3.29 -2.5,-4.03v2.21l2.45,2.45c0.03,-0.2 0.05,-0.41 0.05,-0.63zM19,12c0,0.94 -0.2,1.82 -0.54,2.64l1.51,1.51C20.63,14.91 21,13.5 21,12c0,-4.28 -2.99,-7.86 -7,-8.77v2.06c2.89,0.86 5,3.54 5,6.71zM4.27,3L3,4.27 7.73,9L3,9v6h4l5,5v-6.73l4.25,4.25c-0.67,0.52 -1.42,0.93 -2.25,1.18v2.06c1.38,-0.31 2.63,-0.95 3.69,-1.81L19.73,21 21,19.73l-9,-9L4.27,3zM12,4L9.91,6.09 12,8.18L12,4z"
private let fillData =
    "M7,14L5,14v5h5v-2L7,17v-3zM5,10h2L7,7h3L10,5L5,5v5zM17,17h-3v2h5v-5h-2v3zM14,5v2h3v3h2L19,5h-5z"
private let leaveData =
    "M5,16h3v3h2v-5L5,14v2zM8,8L5,8v2h5L10,5L8,5v3zM14,19h2v-3h3v-2h-5v5zM16,8L16,5h-2v5h5L19,8h-3z"
private let volumeStep: Float = 0.1

/// Mute, volume and full screen, for a mouse and a keyboard (left and right on the volume bar).
@Composable
func ScreenAndSound(
    _ engine: any VideoEngine,
    hazeState: HazeState,
    onUse: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    if let player = (engine as? LibraryVideoEngine)?.player {
        let snapshot = player.snapshot.value
        Row(modifier, horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
            CircleGlassButton(
                label: snapshot.isMuted ? "Sound on" : "Mute",
                hazeState: hazeState,
                onClick: {
                    player.setMuted(!player.snapshot.value.isMuted)
                    onUse()
                },
            ) { Icon(snapshot.isMuted ? mutedData : speakerData) }
            VolumeBar(player, onUse: onUse)
            CircleGlassButton(
                label: snapshot.isFullScreen ? "Leave full screen" : "Full screen",
                hazeState: hazeState,
                onClick: {
                    player.setFullScreen(!player.snapshot.value.isFullScreen)
                    onUse()
                },
            ) { Icon(snapshot.isFullScreen ? leaveData : fillData) }
        }
    }
}

@Composable
private func Icon(_ data: String) {
    let ink = LocalGlassColors.current.onGlass
    let path = remember(data) { PathParser().parsePathString(data).toPath() }
    Canvas(Modifier.empty.size(20)) { scope in
        scope.scale(scope.size.width / 24, scope.size.height / 24, pivot: .zero) {
            scope.drawPath(path, color: ink)
        }
    }
}

@Composable
private func VolumeBar(_ player: any VideoPlayerEngine, onUse: @escaping () -> Void) {
    let source = remember { MutableInteractionSource() }
    let focused = source.collectIsFocusedAsState().value
    let used = rememberUpdatedState(onUse)
    let drawn = volumeInput(
        Modifier.empty.width(88).height(24)
            .testTag("volume")
            .focusable(interactionSource: source),
        player: player,
        used: used,
    )
    let volume = player.snapshot.value.isMuted ? 0 : CGFloat(player.snapshot.value.volume)
    Canvas(drawn) { scope in drawVolume(scope, volume: volume, focused: focused) }
}

/// Setting a volume also ends muting.
private func setVolume(
    _ volume: Float,
    of player: any VideoPlayerEngine,
    used: UpdatedRef<() -> Void>,
) {
    player.setVolume(min(max(volume, 0), 1))
    player.setMuted(false)
    used.value()
}

/// Left and right keys step the volume; a tap or a drag sets it.
private func volumeInput(
    _ modifier: Modifier = .empty,
    player: any VideoPlayerEngine,
    used: UpdatedRef<() -> Void>,
) -> Modifier {
    modifier
        .onKeyEvent { event in
            guard event.key == Key.DirectionLeft || event.key == Key.DirectionRight else {
                return false
            }
            if event.type == .keyDown {
                let step = event.key == Key.DirectionRight ? volumeStep : -volumeStep
                setVolume(player.snapshot.value.volume + step, of: player, used: used)
            }
            return true
        }
        .pointerInput(ObjectIdentifier(player)) { scope in
            try await scope.detectTapGestures(onTap: { point in
                let volume = Float(point.x / CGFloat(max(scope.size.width, 1)))
                setVolume(volume, of: player, used: used)
            })
        }
        .pointerInput(ObjectIdentifier(player)) { scope in
            try await scope.detectHorizontalDragGestures(onHorizontalDrag: { change, _ in
                change.consume()
                let volume = Float(change.position.x / CGFloat(max(scope.size.width, 1)))
                setVolume(volume, of: player, used: used)
            })
        }
}

private func drawVolume(_ scope: DrawScope, volume: CGFloat, focused: Bool) {
    let width = scope.size.width
    let middle = scope.size.height / 2
    for (length, color) in [
        (width, Color(1, 1, 1, 0.25)), (width * volume, Color(1, 1, 1, 1)),
    ] where length > 0 {
        scope.drawRoundRect(
            color,
            topLeft: CGPoint(x: 0, y: middle - 2),
            size: CGSize(width: length, height: 4),
            cornerRadius: 2,
        )
    }
    scope.drawCircle(
        Color(0xFFFF_FFFF),
        radius: focused ? 9 : 6,
        center: CGPoint(x: width * volume, y: middle),
    )
}
