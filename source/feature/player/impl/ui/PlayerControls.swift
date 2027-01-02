// swiftlint:disable line_length - SVG path data, kept as one string each
import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The player's controls that aren't the PlaybackBar: the clock, the bar to drag, the settings
// button and its panels.

private let positionTickMs: UInt64 = 500
private let barHeight: CGFloat = 24
private let trackThickness: CGFloat = 4
private let thumbRadius: CGFloat = 8
private let streamsData =
    "M3,17v2h6v-2L3,17zM3,5v2h10L13,5L3,5zM13,21v-2h8v-2h-8v-2h-2v6h2zM7,9v2L3,11v2h4v2h2L9,9L7,9zM21,13v-2L11,11v2h10zM15,9h2L17,7h4L21,5h-4L17,3h-2v6z"

/// The engine's position in ms, read twice a second. Read it only where it's drawn, so only that
/// redraws as the video plays.
@Composable
func rememberPlayerPosition(_ engine: any VideoEngine) -> MutableState<Int64> {
    let position = remember(ObjectIdentifier(engine)) { mutableStateOf(engine.positionMs) }
    LaunchedEffect(ObjectIdentifier(engine)) { _ in
        while !Task.isCancelled {
            position.value = engine.positionMs
            try? await Task.sleep(nanoseconds: positionTickMs * 1_000_000)
        }
    }
    return position
}

/// How far the video is loaded, in ms, read as often as the position.
@Composable
func rememberLoaded(_ engine: any VideoEngine) -> MutableState<Int64> {
    let loaded = remember(ObjectIdentifier(engine)) { mutableStateOf(engine.bufferedMs) }
    LaunchedEffect(ObjectIdentifier(engine)) { _ in
        while !Task.isCancelled {
            loaded.value = engine.bufferedMs
            try? await Task.sleep(nanoseconds: positionTickMs * 1_000_000)
        }
    }
    return loaded
}

/// The time, one view: "0:42:10 / 2:10:39", the time so far and the length. `position` is read only
/// here.
@Composable
func PlaybackTime(position: ReadState<Int64>, durationMs: Int64?, modifier: Modifier = .empty) {
    let now = clock(.milliseconds(position.value))
    BasicText(
        durationMs.map { "\(now) / \(clock(.milliseconds($0)))" } ?? now,
        modifier: modifier,
        style: LocalAppTypography.current.labelLarge.copy(color: Color(0xFFFF_FFFF)),
    )
}

/// The bar a finger or a mouse drags (a remote skips with left and right instead). `onSeek` when
/// let go or tapped.
@Composable
func PlaybackTimeline(
    position: ReadState<Int64>,
    loaded: ReadState<Int64>,
    durationMs: Int64,
    onTouch: @escaping () -> Void,
    onSeek: @escaping (Int64) -> Void,
    modifier: Modifier = .empty,
) {
    // Where the finger is, as a part of the bar; below zero while there is none.
    let dragged = remember { mutableStateOf(Float(-1)) }
    let seek = rememberUpdatedState(onSeek)
    let touch = rememberUpdatedState(onTouch)
    let drawn = scrubbed(
        modifier.fillMaxWidth().height(barHeight)
            .semantics { $0.contentDescription = "Timeline" },
        durationMs: durationMs,
        dragged: dragged,
        seek: seek,
        touch: touch,
    )
    Canvas(drawn) { scope in
        let played =
            dragged.value >= 0
            ? CGFloat(dragged.value)
            : part(of: durationMs, at: position.value)
        drawTimeline(scope, played: played, ahead: part(of: durationMs, at: loaded.value))
    }
}

/// A tap seeks there; a drag follows the finger and seeks when let go.
private func scrubbed(
    _ modifier: Modifier = .empty,
    durationMs: Int64,
    dragged: MutableState<Float>,
    seek: UpdatedRef<(Int64) -> Void>,
    touch: UpdatedRef<() -> Void>,
) -> Modifier {
    modifier
        .pointerInput(durationMs) { scope in
            try await scope.detectTapGestures(onTap: { point in
                let fraction = along(point.x, width: scope.size.width)
                seek.value(Int64(Double(fraction) * Double(durationMs)))
            })
        }
        .pointerInput(durationMs) { scope in
            try await scope.detectHorizontalDragGestures(
                onDragStart: { point in
                    touch.value()
                    dragged.value = Float(along(point.x, width: scope.size.width))
                },
                onDragEnd: {
                    if dragged.value >= 0 {
                        seek.value(Int64(Double(dragged.value) * Double(durationMs)))
                    }
                    dragged.value = -1
                },
                onDragCancel: { dragged.value = -1 },
                onHorizontalDrag: { change, _ in
                    change.consume()
                    dragged.value = Float(along(change.position.x, width: scope.size.width))
                },
            )
        }
}

/// How far along a bar of `width` the point `x` is, from 0 to 1.
private func along(_ x: CGFloat, width: CGFloat) -> CGFloat {
    min(max(x / CGFloat(max(width, 1)), 0), 1)
}

private func part(of durationMs: Int64, at positionMs: Int64) -> CGFloat {
    min(max(CGFloat(positionMs) / CGFloat(max(durationMs, 1)), 0), 1)
}

/// The track, what is loaded, what has played, and the thumb.
private func drawTimeline(_ scope: DrawScope, played: CGFloat, ahead: CGFloat) {
    let width = scope.size.width
    let middle = scope.size.height / 2
    for (length, color) in [
        (width, Color(1, 1, 1, 0.25)), (width * ahead, Color(1, 1, 1, 0.3)),
        (width * played, Color(1, 1, 1, 1)),
    ] where length > 0 {
        scope.drawRoundRect(
            color,
            topLeft: CGPoint(x: 0, y: middle - trackThickness / 2),
            size: CGSize(width: length, height: trackThickness),
            cornerRadius: trackThickness / 2,
        )
    }
    scope.drawCircle(
        Color(0xFFFF_FFFF),
        radius: thumbRadius,
        center: CGPoint(x: width * played, y: middle),
    )
}

/// Opens the playback settings (version, audio, subtitles, stream).
@Composable
func PlaybackSettingsButton(
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    let ink = LocalGlassColors.current.onGlass
    let path = remember { PathParser().parsePathString(streamsData).toPath() }
    HourGlassCircleButton(
        label: "Playback",
        hazeState: hazeState,
        onClick: onClick,
        modifier: modifier,
        labelBeforeIcon: true,
    ) {
        Canvas(Modifier.empty.size(20)) { scope in
            scope.scale(scope.size.width / 24, scope.size.height / 24, pivot: .zero) {
                scope.drawPath(path, color: ink)
            }
        }
    }
}

/// Which playback panel is open in the player.
enum PlayerSheet: Equatable {
    /// Version, audio, subtitles and stream, each with its current pick.
    case settings
    /// One of version / audio / subtitles' options.
    case choose(PlaybackSetting)
    /// The ways the server can stream it.
    case stream
    /// How large a stream to ask the server for.
    case quality
}

/// The open playback panel, if any (`sheet`), and moving between them: the settings list opens a
/// setting's options or the stream picker; picking closes. Each is its own window
/// (`HourGlassSheet`), above the video.
@Composable
func PlayerSheets(
    _ sheet: PlayerSheet?,
    nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    onShow: @escaping (PlayerSheet?) -> Void,
    position: @escaping () -> Int64,
) {
    switch sheet {
        case nil: break
        case .settings:
            PlaybackSettingsSheet(
                nowPlaying,
                onOpen: { onShow(.choose($0)) },
                onOpenStream: { onShow(.stream) },
                onOpenQuality: { onShow(.quality) },
                onReportBadEnding: {
                    eventSink(.reportBadEnding(position()))
                    onShow(nil)
                },
                onStats: {
                    eventSink(.statsShown(nowPlaying.stats == nil))
                    onShow(nil)
                },
                onDismiss: { onShow(nil) },
            )
        case .choose(let setting):
            PlaybackOptionsSheet(
                setting,
                nowPlaying.settings,
                onSelect: { eventSink(.optionPicked(setting, $0)) },
                onDismiss: { onShow(nil) },
            )
        case .stream:
            StreamPickerSheet(
                nowPlaying.streamOptions,
                onPick: { eventSink(.streamSelected($0)) },
                onDismiss: { onShow(nil) },
            )
        case .quality:
            QualitySheet(
                nowPlaying.quality?.wish ?? .auto,
                onPick: { eventSink(.qualityPicked($0)) },
                onDismiss: { onShow(nil) },
            )
    }
}

@Composable
private func SheetTitle(_ title: String) {
    BasicText(
        title,
        modifier: Modifier.empty.padding(bottom: 16),
        style: LocalAppTypography.current.headlineSmall.copy(
            color: LocalGlassColors.current.onGlass
        ),
    )
}

/// Version, audio and subtitles (as on the details page), then how it's streamed, then "Report a
/// bad ending". OK on a line opens its options (or reports); BACK closes.
@Composable
private func PlaybackSettingsSheet(
    _ nowPlaying: NowPlaying,
    onOpen: @escaping (PlaybackSetting) -> Void,
    onOpenStream: @escaping () -> Void,
    onOpenQuality: @escaping () -> Void,
    onReportBadEnding: @escaping () -> Void,
    onStats: @escaping () -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss, spacing: 4) {
        SheetTitle("Playback")
        PlaybackSummary(nowPlaying.settings, onOpen: onOpen)
        if let quality = nowPlaying.quality {
            ChoiceLine(
                name: nil,
                value: "Quality: \(quality.wish.label)",
                detail: statusLine(
                    how: quality.how,
                    stats: nowPlaying.player.controller.engine.stats,
                ),
                onClick: onOpenQuality,
                detailLines: 3,
            )
        }
        if let playing = nowPlaying.streamOptions.first(where: { $0.selected }) {
            ChoiceLine(
                name: nil,
                value: "Stream: \(playing.label)",
                detail: playing.detail,
                onClick: onOpenStream,
            )
        }
        ChoiceLine(
            name: nil,
            value: "Stats for nerds",
            detail: nowPlaying.stats == nil ? "Off" : "On",
            onClick: onStats,
        )
        ChoiceLine(
            name: nil,
            value: "Report a bad ending",
            detail: "It stops too early, or runs on past the end",
            onClick: onReportBadEnding,
        )
    }
}

@Composable
private func QualitySheet(
    _ wish: QualityWish,
    onPick: @escaping (QualityWish) -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss, spacing: 4) {
        let picked = remember { FocusRequester() }
        SheetTitle("Quality")
        for option in QualityWish.allCases {
            key(option.rawValue) {
                ChoiceLine(
                    name: nil,
                    value: option.label,
                    detail: option == .auto ? "What this screen and network manage" : "",
                    onClick: {
                        onPick(option)
                        onDismiss()
                    },
                    modifier: option == wish ? Modifier.empty.focusRequester(picked) : .empty,
                    picked: option == wish,
                )
            }
        }
        LaunchedEffect(runOnce) { _ in _ = await picked.requestWhenReady() }
    }
}

/// The ways the server can stream this (direct play, remux, transcode), the playing one ticked and
/// focused first.
@Composable
private func StreamPickerSheet(
    _ options: [StreamOption],
    onPick: @escaping (Int) -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss, spacing: 4) {
        let picked = remember { FocusRequester() }
        SheetTitle("Stream")
        for (index, option) in options.enumerated() {
            key(index) {
                ChoiceLine(
                    name: nil,
                    value: option.label,
                    detail: option.detail,
                    onClick: {
                        onPick(index)
                        onDismiss()
                    },
                    modifier: option.selected ? Modifier.empty.focusRequester(picked) : .empty,
                    picked: option.selected,
                )
            }
        }
        LaunchedEffect(runOnce) { _ in _ = await picked.requestWhenReady() }
    }
}
