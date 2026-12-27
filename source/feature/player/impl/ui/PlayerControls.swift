import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The player's controls that aren't the PlaybackBar: the clock, the bar to drag, the settings button and its panels.

private let positionTickMs: UInt64 = 500
private let barHeight: CGFloat = 24
private let trackThickness: CGFloat = 4
private let thumbRadius: CGFloat = 8
private let streamsData = "M3,17v2h6v-2L3,17zM3,5v2h10L13,5L3,5zM13,21v-2h8v-2h-8v-2h-2v6h2zM7,9v2L3,11v2h4v2h2L9,9L7,9zM21,13v-2L11,11v2h10zM15,9h2L17,7h4L21,5h-4L17,3h-2v6z"

/// The engine's position in ms, read twice a second. Read it only where it's drawn, so only that redraws as the video plays.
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

/// The time, one view: "0:42:10 / 2:10:39", the time so far and the length. `position` is read only here.
@Composable
func PlaybackTime(position: MutableState<Int64>, durationMs: Int64?, modifier: Modifier = .empty) {
    let now = clock(.milliseconds(position.value))
    BasicText(durationMs.map { "\(now) / \(clock(.milliseconds($0)))" } ?? now,
              modifier: modifier, style: LocalAppTypography.current.labelLarge.copy(color: Color(0xFFFFFFFF)))
}

/// The bar a finger or a mouse drags (a remote skips with left and right instead). `onSeek` when let go or tapped.
@Composable
func PlaybackTimeline(position: MutableState<Int64>, durationMs: Int64, onTouch: @escaping () -> Void, onSeek: @escaping (Int64) -> Void,
                      modifier: Modifier = .empty) {
    // Where the finger is, as a part of the bar; below zero while there is none.
    let dragged = remember { mutableStateOf(Float(-1)) }
    let seek = rememberUpdatedState(onSeek)
    let touch = rememberUpdatedState(onTouch)
    let drawn = modifier.fillMaxWidth().height(barHeight)
        .pointerInput(durationMs) { scope in
            try await scope.detectTapGestures(onTap: { point in
                let fraction = min(max(point.x / CGFloat(max(scope.size.width, 1)) * 1, 0), 1)
                seek.value(Int64(Double(fraction) * Double(durationMs)))
            })
        }
        .pointerInput(durationMs) { scope in
            try await scope.detectHorizontalDragGestures(
                onDragStart: { point in
                    touch.value()
                    dragged.value = Float(min(max(point.x / CGFloat(max(scope.size.width, 1)), 0), 1))
                },
                onDragEnd: {
                    if dragged.value >= 0 { seek.value(Int64(Double(dragged.value) * Double(durationMs))) }
                    dragged.value = -1
                },
                onDragCancel: { dragged.value = -1 },
                onHorizontalDrag: { change, _ in
                    change.consume()
                    dragged.value = Float(min(max(change.position.x / CGFloat(max(scope.size.width, 1)), 0), 1))
                })
        }
    Canvas(drawn) { scope in
        let width = scope.size.width
        let middle = scope.size.height / 2
        let played = dragged.value >= 0 ? CGFloat(dragged.value) : min(max(CGFloat(position.value) / CGFloat(max(durationMs, 1)), 0), 1)
        for (length, color) in [(width, Color(1, 1, 1, 0.25)), (width * played, Color(1, 1, 1, 1))] where length > 0 {
            scope.drawRoundRect(color, topLeft: CGPoint(x: 0, y: middle - trackThickness / 2),
                                size: CGSize(width: length, height: trackThickness), cornerRadius: trackThickness / 2)
        }
        scope.drawCircle(Color(0xFFFFFFFF), radius: thumbRadius, center: CGPoint(x: width * played, y: middle))
    }
}

/// Opens the playback settings (version, audio, subtitles, stream).
@Composable
func PlaybackSettingsButton(hazeState: HazeState, onClick: @escaping () -> Void, modifier: Modifier = .empty) {
    let ink = LocalGlassColors.current.onGlass
    let path = remember { PathParser().parsePathString(streamsData).toPath() }
    CircleGlassButton(label: "Playback", hazeState: hazeState, onClick: onClick, modifier: modifier, labelBeforeIcon: true) {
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
}

/// The open playback panel, if any (`sheet`), and moving between them: the settings list opens a setting's options or the stream picker;
/// picking closes. Each is its own window (`HourGlassSheet`), above the video.
@Composable
func PlayerSheets(_ sheet: PlayerSheet?, nowPlaying: NowPlaying, eventSink: EventSinkOf, onShow: @escaping (PlayerSheet?) -> Void,
                  position: @escaping () -> Int64) {
    switch sheet {
    case nil: break
    case .settings:
        PlaybackSettingsSheet(nowPlaying, onOpen: { onShow(.choose($0)) }, onOpenStream: { onShow(.stream) },
                              onReportBadEnding: {
                                  eventSink(.reportBadEnding(position()))
                                  onShow(nil)
                              },
                              onDismiss: { onShow(nil) })
    case .choose(let setting):
        if let choice = nowPlaying.settings[setting] {
            PlaybackOptionsSheet(setting, choice, onSelect: { eventSink(.optionPicked(setting, $0)) }, onDismiss: { onShow(nil) })
        }
    case .stream:
        StreamPickerSheet(nowPlaying.streamOptions, onPick: { eventSink(.streamSelected($0)) }, onDismiss: { onShow(nil) })
    }
}

typealias EventSinkOf = (PlayerEvent) -> Void

@Composable
private func SheetTitle(_ title: String) {
    BasicText(title, modifier: Modifier.empty.padding(bottom: 16),
              style: LocalAppTypography.current.headlineSmall.copy(color: LocalGlassColors.current.onGlass))
}

/// Version, audio and subtitles (as on the details page), then how it's streamed, then "Report a bad ending". OK on a line opens its options
/// (or reports); BACK closes.
@Composable
private func PlaybackSettingsSheet(_ nowPlaying: NowPlaying, onOpen: @escaping (PlaybackSetting) -> Void,
                                   onOpenStream: @escaping () -> Void, onReportBadEnding: @escaping () -> Void,
                                   onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss, spacing: 4) {
        let first = remember { FocusRequester() }
        let settings = PlaybackSetting.allCases.filter { nowPlaying.settings[$0] != nil }
        let firstOpens = settings.first { nowPlaying.settings[$0]?.changeable == true }
        SheetTitle("Playback")
        for setting in settings {
            key(setting) {
                let choice = nowPlaying.settings[setting]
                ChoiceLine(name: setting.title, value: choice?.selected?.short ?? "—", detail: choice?.selected?.detail,
                           onClick: choice?.changeable == true ? { onOpen(setting) } : nil,
                           modifier: setting == firstOpens ? Modifier.empty.focusRequester(first) : .empty)
            }
        }
        if let playing = nowPlaying.streamOptions.first(where: { $0.selected }) {
            ChoiceLine(name: nil, value: "Stream: \(playing.label)", detail: playing.detail, onClick: onOpenStream,
                       modifier: firstOpens == nil ? Modifier.empty.focusRequester(first) : .empty)
        }
        ChoiceLine(name: nil, value: "Report a bad ending", detail: "It stops too early, or runs on past the end",
                   onClick: onReportBadEnding)
        LaunchedEffect(true) { _ in _ = await first.requestWhenReady() }
    }
}

/// The options for `setting`, the picked one ticked and focused first. OK picks one and closes; BACK closes.
@Composable
private func PlaybackOptionsSheet(_ setting: PlaybackSetting, _ choice: PlaybackChoice, onSelect: @escaping (String?) -> Void,
                                  onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss, spacing: 4) {
        let picked = remember { FocusRequester() }
        let pickedIndex = max(choice.options.firstIndex { $0.id == choice.selectedId } ?? 0, 0)
        SheetTitle(setting.title)
        for (index, option) in choice.options.enumerated() {
            key(option.id ?? "off") {
                // The chip's wording ("4K Dolby Vision P7 (HEVC)"), so the options match what's shown.
                ChoiceLine(name: nil, value: option.short, detail: option.detail,
                           onClick: {
                               onSelect(option.id)
                               onDismiss()
                           },
                           modifier: index == pickedIndex ? Modifier.empty.focusRequester(picked) : .empty,
                           picked: option.id == choice.selectedId)
            }
        }
        LaunchedEffect(choice.selectedId ?? "off") { _ in _ = await picked.requestWhenReady() }
    }
}

/// The ways the server can stream this (direct play, remux, transcode), the playing one ticked and focused first.
@Composable
private func StreamPickerSheet(_ options: [StreamOption], onPick: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss, spacing: 4) {
        let picked = remember { FocusRequester() }
        SheetTitle("Stream")
        for (index, option) in options.enumerated() {
            key(index) {
                ChoiceLine(name: nil, value: option.label, detail: option.detail,
                           onClick: {
                               onPick(index)
                               onDismiss()
                           },
                           modifier: option.selected ? Modifier.empty.focusRequester(picked) : .empty, picked: option.selected)
            }
        }
        LaunchedEffect(true) { _ in _ = await picked.requestWhenReady() }
    }
}
