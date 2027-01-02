import CorePresenter
import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

/// What's over the video, in the colours of the title last shown behind the app: the video can't be
/// blurred, so the glass buttons get a shade of those colours to blur, rising from the bottom and
/// falling from the top.
@Composable
func ControlsOverVideo(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    hazeState: HazeState,
    onSettings: @escaping () -> Void,
    onControlsHeight: @escaping (CGFloat) -> Void,
    onTitleHeight: @escaping (CGFloat) -> Void,
    onBack: @escaping () -> Void,
) {
    // Read only while there are controls to draw it: nothing wakes for it while they are hidden.
    let position = rememberPlayerPosition(nowPlaying.player.controller.engine)
    let average = (LocalBackdrop.current?.shown?.glassColors ?? LocalGlassColors.current).average
    let colors = GlassColors(isDark: true, average: average)
    CompositionLocalProvider(LocalGlassColors.provides(colors)) {
        Box(Modifier.empty.fillMaxSize().hazeSource(hazeState).background(controlsShade(colors))) {}
        ControlsLaidOut(
            nowPlaying,
            eventSink: eventSink,
            hazeState: hazeState,
            position: position.readOnly,
            onPosition: { position.value = $0 },
            onSettings: onSettings,
            onControlsHeight: onControlsHeight,
            onTitleHeight: onTitleHeight,
            onBack: onBack,
        )
    }
}

/// Strong at the bottom, where the buttons are; lighter at the top, under the title; none over the
/// middle of the picture.
private func controlsShade(_ colors: GlassColors) -> Brush {
    let clear = colors.shade(0)
    return Brush.verticalGradient([colors.shade(0.6), clear, clear, clear, colors.shade(0.9)])
}

/// The title and picks at the top, the time, the bar and the buttons below.
@Composable
private func ControlsLaidOut(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    hazeState: HazeState,
    position: ReadState<Int64>,
    onPosition: @escaping (Int64) -> Void,
    onSettings: @escaping () -> Void,
    onControlsHeight: @escaping (CGFloat) -> Void,
    onTitleHeight: @escaping (CGFloat) -> Void,
    onBack: @escaping () -> Void,
) {
    let phone = LocalLayoutStyle.current == .phone
    let edge = screenSidePadding()
    // The buttons, or only the title and time; kept as it was while the controls fade out.
    let withButtons = remember { mutableStateOf(false) }
    let controls = nowPlaying.controls
    SideEffect { if controls != .hidden { withButtons.value = controls == .all } }

    Box(Modifier.empty.fillMaxSize().safeDrawingPadding()) {
        CornerBackButton(
            hazeState: hazeState,
            onClick: onBack,
            modifier: Modifier.empty.align(.topStart),
            inPhoneStyle: true,
        )
        PlayingTitle(
            nowPlaying,
            modifier: Modifier.empty.align(.topStart).onSizeChanged { onTitleHeight($0.height) },
        )
        // A phone's bar is full: the settings go to the top corner.
        if phone && withButtons.value {
            PlaybackSettingsButton(
                hazeState: hazeState,
                onClick: onSettings,
                modifier: Modifier.empty.align(.topEnd).padding(edge),
            )
        }
        BottomControls(
            nowPlaying,
            eventSink: eventSink,
            hazeState: hazeState,
            position: position,
            onPosition: onPosition,
            withButtons: withButtons.value,
            onSettings: onSettings,
            onHeight: onControlsHeight,
            modifier: Modifier.empty.align(.bottomCenter),
        )
    }
}

/// The time and the bar, and under them the buttons.
@Composable
private func BottomControls(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    hazeState: HazeState,
    position: ReadState<Int64>,
    onPosition: @escaping (Int64) -> Void,
    withButtons: Bool,
    onSettings: @escaping () -> Void,
    onHeight: @escaping (CGFloat) -> Void,
    modifier: Modifier = .empty,
) {
    let phone = LocalLayoutStyle.current == .phone
    let edge = screenSidePadding()
    Column(
        modifier.fillMaxWidth()
            .onSizeChanged { onHeight($0.height) }
            .padding(start: edge, end: edge, bottom: edge),
        verticalArrangement: .spacedBy(phone ? 12 : 16),
        horizontalAlignment: .center,
    ) {
        PlayingTime(
            nowPlaying,
            eventSink: eventSink,
            position: position,
            onPosition: onPosition,
        )
        if withButtons {
            ControlButtons(
                nowPlaying,
                eventSink: eventSink,
                hazeState: hazeState,
                withSettings: !phone,
                onSettings: onSettings,
            )
        }
    }
}

/// The title and the picks at the top, clear of the back button and the window's own buttons.
@Composable
private func PlayingTitle(_ nowPlaying: NowPlaying, modifier: Modifier = .empty) {
    let phone = LocalLayoutStyle.current == .phone
    let edge = screenSidePadding()
    let notes = [nowPlaying.picks, nowPlaying.notice].compactMap { $0 }.joined(separator: "\n")
    Column(
        modifier
            .padding(
                start: edge,
                top: windowButtonsLine() == nil ? max(edge, windowButtonsInset().top) : 0,
                end: phone ? edge + 56 : edge,
            ),
        spacing: 12,
    ) {
        HeaderBackSlot(columnStart: edge) { BackButtonRoom(inPhoneStyle: true) }
        TitleBlock(nowPlaying.title, notes, modifier: .empty)
    }
}

/// The time so far and the length, and without a remote the bar to seek with.
@Composable
private func PlayingTime(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    position: ReadState<Int64>,
    onPosition: @escaping (Int64) -> Void,
) {
    let controls = nowPlaying.controls
    // One view (see `PlaybackTime`).
    PlaybackTime(position: position, durationMs: nowPlaying.durationMs)
    let loaded = rememberLoaded(nowPlaying.player.controller.engine)
    if LocalInputStyle.current != .remote, let durationMs = nowPlaying.durationMs {
        PlaybackTimeline(
            position: position,
            loaded: loaded.readOnly,
            durationMs: durationMs,
            onTouch: { eventSink(.showControls(controls)) },
            onSeek: {
                onPosition(nowPlaying.rewindAllowed ? $0 : max($0, position.value))
                eventSink(.seekTo($0))
                eventSink(.showControls(controls))
            },
        )
    }
}

/// What the bar's buttons around play / pause do; nil: that button isn't there.
private struct BarSteps {
    let rewind: (() -> Void)?
    let previousChapter: (() -> Void)?
    let nextChapter: (() -> Void)?
}

private func barSteps(_ nowPlaying: NowPlaying, eventSink: @escaping (PlayerEvent) -> Void)
    -> BarSteps
{
    let chapters = nowPlaying.chapterStartsMs
    // Like a tape: each press 1.5×, 3×, 6×, then playing again; play stops it.
    let rewind: (() -> Void)? =
        nowPlaying.rewindAllowed ? { eventSink(.tapePressed(.rewind)) } : nil
    // An episode: previous goes to the episode before; a movie: its previous chapter.
    let previousChapter: (() -> Void)? =
        nowPlaying.hasPreviousEpisode
        ? { eventSink(.previousEpisode) }
        : !chapters.isEmpty && nowPlaying.rewindAllowed ? { eventSink(.previousChapter) } : nil
    // An episode: next goes to the next episode; a movie: its next chapter.
    let nextChapter: (() -> Void)? =
        nowPlaying.hasNextEpisode
        ? { eventSink(.nextEpisode) }
        : !chapters.isEmpty ? { eventSink(.nextChapter) } : nil
    return BarSteps(rewind: rewind, previousChapter: previousChapter, nextChapter: nextChapter)
}

/// The row of buttons, with the settings at its far end; play / pause takes the focus as it
/// appears.
@Composable
private func ControlButtons(
    _ nowPlaying: NowPlaying,
    eventSink: @escaping (PlayerEvent) -> Void,
    hazeState: HazeState,
    withSettings: Bool,
    onSettings: @escaping () -> Void,
) {
    let focusMap = remember { FocusMap() }
    let engine = nowPlaying.player.controller.engine
    let playing = remember(ObjectIdentifier(engine)) {
        derivedStateOf { engine.status == .playing || engine.status == .buffering }
    }
    .value
    let steps = barSteps(nowPlaying, eventSink: eventSink)

    Box(Modifier.empty.fillMaxWidth()) {
        PlaybackBar(
            hazeState: hazeState,
            onPrevious: steps.rewind,
            onPlayPause: { eventSink(.playPause) },
            onNext: { eventSink(.tapePressed(.fastForward)) },
            modifier: Modifier.empty.align(.center),
            isPlaying: nowPlaying.scan == nil && playing && !nowPlaying.ended,
            onPreviousChapter: steps.previousChapter,
            onNextChapter: steps.nextChapter,
            playPauseRequester: focusMap.requester(.playPause),
        )
        // Volume and full screen at the near end, where the platform has no buttons of its own; not
        // on a phone.
        if withSettings {
            ScreenAndSound(
                engine,
                hazeState: hazeState,
                onUse: { eventSink(.showControls(nowPlaying.controls)) },
                modifier: Modifier.empty.align(.centerStart),
            )
        }
        // Playback settings (version, audio, subtitles, stream), at the far end.
        if withSettings {
            PlaybackSettingsButton(
                hazeState: hazeState,
                onClick: onSettings,
                modifier: Modifier.empty.align(.centerEnd)
                    .focusRequester(focusMap.requester(.settings)),
            )
        }
    }
    FocusesPlayPause(nowPlaying, focusMap: focusMap)
}

/// Again when rewinding goes off: the focused button may be one that just went.
@Composable
private func FocusesPlayPause(_ nowPlaying: NowPlaying, focusMap: FocusMap) {
    LaunchedEffect(nowPlaying.controls == .all, nowPlaying.rewindAllowed) { _ in
        if nowPlaying.controls == .all {
            _ = await focusMap.requester(.playPause).requestWhenReady()
        }
    }
}

/// The title, and the version / audio / subtitles under it. Strings only, so it skips while
/// playing.
@Composable
private func TitleBlock(_ title: String, _ picks: String, modifier: Modifier = .empty) {
    let typography = LocalAppTypography.current
    Column(modifier, verticalArrangement: .spacedBy(6)) {
        BasicText(title, style: typography.headlineMedium.copy(color: Color(0xFFFF_FFFF)))
        BasicText(picks, style: typography.labelLarge.copy(color: Color(1, 1, 1, 0.8)))
    }
}
