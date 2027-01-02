import CorePresenter
import CoreUI
import CoreUILogic
import FeaturePlayerApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideo

private let tvEdge: CGFloat = 48

/// Before the sign shows, so a short wait doesn't flash it; then how long before it says more. A
/// spinner shows by itself (see `playbackSpinner`), and only the words come from here.
private let signAfterMs: UInt64 = 300
private let longWaitMs: UInt64 = playbackSpinner ? 4700 : 6000

/// While the video is waited for (before the first picture, after a seek, when it runs dry): the
/// board that stands for loading, in the middle, and after a while what is taking long.
@Composable
func BufferingSign(_ nowPlaying: NowPlaying, hazeState: HazeState) {
    let engine = nowPlaying.player.controller.engine
    // Read through these: the position changes several times a second, and only these two facts
    // matter here.
    let waiting = remember(ObjectIdentifier(engine)) {
        derivedStateOf {
            (engine.status == .buffering || engine.status == .idle) && !engine.needsTap
        }
    }
    .value
    let wait = rememberWait(waiting)
    if waiting && wait != .short, let message = nowPlaying.waitMessage {
        WaitingBoard(nowPlaying, message: message, long: wait == .long, hazeState: hazeState)
    }
}

/// How long the video has been waited for.
private enum Wait {
    case short, shown, long
}

@Composable
private func rememberWait(_ waiting: Bool) -> Wait {
    let wait = remember { mutableStateOf(Wait.short) }
    LaunchedEffect(waiting) { _ in
        wait.value = .short
        guard waiting else { return }
        do {
            try await Task.sleep(nanoseconds: signAfterMs * 1_000_000)
            wait.value = .shown
            try await Task.sleep(nanoseconds: longWaitMs * 1_000_000)
            wait.value = .long
        } catch {}
    }
    return wait.value
}

@Composable
private func WaitingBoard(
    _ nowPlaying: NowPlaying,
    message: LoadingMessage,
    long: Bool,
    hazeState: HazeState,
) {
    Column(
        Modifier.empty.fillMaxSize(),
        verticalArrangement: .center,
        horizontalAlignment: .center,
    ) {
        if !playbackSpinner {
            LoadingBoard(
                destination: message.destination,
                phrases: message.phrases,
                accent: message.accent.color,
                size: .small,
                frame: .glass,
                hazeState: hazeState,
            )
        }
        if long {
            BasicText(
                nowPlaying.stream.method == .transcode
                    ? "The server is converting this video. It can take a while."
                    : "Still loading from the server.",
                modifier: Modifier.empty.padding(top: playbackSpinner ? 120 : 16)
                    .background(Color(0, 0, 0, 0.6), shape: .rounded(10))
                    .padding(horizontal: 16, vertical: 8),
                style: LocalAppTypography.current.labelLarge.copy(color: Color(0xFFFF_FFFF)),
            )
        }
    }
}

/// A browser that wants a click: a button to play, or, playing without sound, one to turn the sound
/// on.
@Composable
func WantsAClick(_ engine: any VideoEngine, hazeState: HazeState) {
    let needs = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.needsTap } }.value
    let paused = remember(ObjectIdentifier(engine)) { derivedStateOf { engine.status == .paused } }
        .value
    if needs {
        Box(Modifier.empty.fillMaxSize(), contentAlignment: paused ? .center : .topCenter) {
            HourGlassButton(
                paused ? "Play" : "Sound off, press to turn on",
                hazeState: hazeState,
                onClick: {
                    engine.setMuted(false)
                    engine.play()
                },
                // Glass alone can't be read over a bright picture.
                modifier: Modifier.empty.padding(tvEdge)
                    .background(Color(0, 0, 0, 0.7), shape: .rounded(14)),
            )
        }
    }
}

/// The tape running fast, VCR style: "▶▶ 3×", big white letters on a dark chip.
@Composable
func TapeScanLabel(_ label: String, modifier: Modifier = .empty) {
    BasicText(
        label,
        modifier: modifier.background(Color(0, 0, 0, 0.55), shape: .rounded(10))
            .padding(horizontal: 16, vertical: 8),
        style: LocalAppTypography.current.headlineMedium.copy(color: Color(0xFFFF_FFFF)),
    )
}

/// Playback failed part way: why, and OK to try the same stream again.
@Composable
func PlaybackStopped(_ message: String, hazeState: HazeState, onRetry: @escaping () -> Void) {
    let retry = remember { FocusRequester() }
    Box(Modifier.empty.fillMaxSize()) {
        ScreenError(message)
        HourGlassButton(
            "Retry",
            hazeState: hazeState,
            onClick: onRetry,
            modifier: Modifier.empty.align(.bottomCenter).padding(bottom: tvEdge * 3)
                .focusRequester(retry),
        )
    }
    LaunchedEffect(runOnce) { _ in _ = await retry.requestWhenReady() }
}
