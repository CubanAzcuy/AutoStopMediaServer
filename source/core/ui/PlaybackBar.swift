import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let buttonGap: CGFloat = 16
private let barIconSize: CGFloat = 20
private let morphMillis = 300

/// The player's buttons, as circle glass buttons: previous chapter, rewind (`onPrevious`),
/// play/pause, fast forward (`onNext`), next chapter. Play/pause is icon only and morphs between
/// play and pause when `isPlaying` changes; the others show their names when focused. Rewind and
/// the chapter buttons only show when given (`onPrevious`: not when rewinding is off;
/// `onPreviousChapter` / `onNextChapter`: e.g. not without chapters). `playPauseRequester`: to put
/// the focus on play/pause.
@Composable
public func PlaybackBar(
    hazeState: HazeState,
    onPrevious: (() -> Void)?,
    onPlayPause: @escaping () -> Void,
    onNext: @escaping () -> Void,
    modifier: Modifier = .empty,
    isPlaying: Bool = false,
    onPreviousChapter: (() -> Void)? = nil,
    onNextChapter: (() -> Void)? = nil,
    playPauseRequester: FocusRequester? = nil,
) {
    // Kept as State and handed to the icon as a closure: it's read while drawing, so the morph
    // doesn't recompose the bar on every frame.
    let morph = animateFloatState(
        isPlaying ? 1 : 0,
        animationSpec: .tween(durationMillis: morphMillis),
    )
    let ownRequester = remember { FocusRequester() }
    let ink = LocalGlassColors.current.onGlass
    Row(modifier, spacing: buttonGap) {
        if let onPreviousChapter {
            ChapterButton(forward: false, hazeState: hazeState, onClick: onPreviousChapter)
        }
        if let onPrevious {
            HourGlassCircleButton(label: "Rewind", hazeState: hazeState, onClick: onPrevious) {
                RewindIcon(size: barIconSize, color: ink)
            }
        }
        HourGlassCircleButton(
            label: "",
            hazeState: hazeState,
            onClick: onPlayPause,
            // Icon only, so its name is said here.
            modifier: Modifier.empty.focusRequester(playPauseRequester ?? ownRequester)
                .semantics { $0.contentDescription = isPlaying ? "Pause" : "Play" },
            prominent: true,
        ) {
            PlayPauseIcon(morph: { CGFloat(morph.value) })
        }
        HourGlassCircleButton(
            label: "Fast forward",
            hazeState: hazeState,
            onClick: onNext,
            labelBeforeIcon: true,
        ) {
            FastForwardIcon(size: barIconSize, color: ink)
        }
        if let onNextChapter {
            ChapterButton(forward: true, hazeState: hazeState, onClick: onNextChapter)
        }
    }
}

@Composable
private func ChapterButton(forward: Bool, hazeState: HazeState, onClick: @escaping () -> Void) {
    HourGlassCircleButton(
        label: forward ? "Next chapter" : "Previous chapter",
        hazeState: hazeState,
        onClick: onClick,
        labelBeforeIcon: forward,
    ) {
        SkipIcon(forward: forward)
    }
}
