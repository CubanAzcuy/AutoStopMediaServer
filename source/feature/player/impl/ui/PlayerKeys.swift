import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A key used here: its repeats and release are too, or the button that gets focus would take them.
private final class UsedKey {
    var key: Key?
}

/// What the keys over the video do.
struct PlayerKeyActions {
    var show: (ControlsShown) -> Void
    var hide: () -> Void
    var seek: (_ forward: Bool) -> Void
    var seekEnded: () -> Void
    var playPause: () -> Void
    var play: () -> Void
    var pause: () -> Void
}

/// The remote or keyboard over the video. With the buttons hidden: LEFT / RIGHT seek and show the
/// time, OK (Space, Enter) toggles and shows the buttons, UP / DOWN show them. With them up, keys
/// move and press them as usual, each keeping them up a while longer, and UP / DOWN hide them.
/// Media keys always work. Takes focus while the buttons are hidden, so keys don't get lost.
@Composable
func playbackKeys(_ controls: ControlsShown, actions: PlayerKeyActions) -> Modifier {
    let root = remember { FocusRequester() }
    let used = remember { UsedKey() }
    let shown = rememberUpdatedState(controls)
    let act = rememberUpdatedState(actions)

    LaunchedEffect(controls) { _ in
        if controls != .all { _ = await root.requestWhenReady() }
    }

    return Modifier.empty
        .focusRequester(root)
        .focusable()
        .onPreviewKeyEvent { event in
            let pressed = event.key
            let actions = act.value
            if pressed == Key.Back { return false }
            if event.type != .keyDown {
                if pressed != used.key { return false }
                used.key = nil
                if pressed == Key.DirectionLeft || pressed == Key.DirectionRight
                    || pressed == Key.MediaRewind
                    || pressed == Key.MediaFastForward
                {
                    actions.seekEnded()
                }
                return true
            }
            if pressed == Key.MediaPlayPause || pressed == Key.MediaPlay
                || pressed == Key.MediaPause
                || pressed == Key.MediaRewind || pressed == Key.MediaFastForward
            {
                if pressed == Key.MediaPlayPause { actions.playPause() }
                if pressed == Key.MediaPlay { actions.play() }
                if pressed == Key.MediaPause { actions.pause() }
                if pressed == Key.MediaRewind { actions.seek(false) }
                if pressed == Key.MediaFastForward { actions.seek(true) }
                actions.show(max(shown.value, .timeline))
                used.key = pressed
                return true
            }
            if shown.value == .all {
                if pressed == used.key && event.repeatCount > 0 { return true }
                used.key = nil
                if pressed == Key.DirectionUp || pressed == Key.DirectionDown {
                    actions.hide()
                } else {
                    actions.show(.all)
                }
                return false
            }
            var handled = true
            if pressed == Key.DirectionLeft || pressed == Key.DirectionRight {
                actions.seek(pressed == Key.DirectionRight)
                actions.show(.timeline)
            } else if pressed == Key.DirectionCenter || pressed == Key.Enter
                || pressed == Key.NumPadEnter || pressed == Key.Spacebar
            {
                actions.playPause()
                actions.show(.all)
            } else if pressed == Key.DirectionUp || pressed == Key.DirectionDown {
                actions.show(.all)
            } else {
                handled = false
            }
            if handled { used.key = pressed }
            return handled
        }
}
