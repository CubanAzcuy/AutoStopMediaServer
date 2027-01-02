import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The player's sheets: settings, quality and streams.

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
