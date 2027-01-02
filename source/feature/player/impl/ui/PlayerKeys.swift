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
            take(event, used: used, shown: shown.value, actions: act.value)
        }
}

/// Whether the key event was used here.
private func take(
    _ event: KeyEvent,
    used: UsedKey,
    shown: ControlsShown,
    actions: PlayerKeyActions,
) -> Bool {
    let pressed = event.key
    if pressed == Key.Back { return false }
    if event.type != .keyDown { return release(pressed, used: used, actions: actions) }
    if isMediaKey(pressed) {
        media(pressed, actions: actions)
        actions.show(max(shown, .timeline))
        used.key = pressed
        return true
    }
    if shown == .all {
        if pressed == used.key && event.repeatCount > 0 { return true }
        used.key = nil
        overButtons(pressed, actions: actions)
        return false
    }
    let handled = overVideo(pressed, actions: actions)
    if handled { used.key = pressed }
    return handled
}

private func release(_ key: Key, used: UsedKey, actions: PlayerKeyActions) -> Bool {
    if key != used.key { return false }
    used.key = nil
    if [Key.DirectionLeft, Key.DirectionRight, Key.MediaRewind, Key.MediaFastForward].contains(key)
    {
        actions.seekEnded()
    }
    return true
}

private func isMediaKey(_ key: Key) -> Bool {
    [Key.MediaPlayPause, Key.MediaPlay, Key.MediaPause, Key.MediaRewind, Key.MediaFastForward]
        .contains(key)
}

private func media(_ key: Key, actions: PlayerKeyActions) {
    if key == Key.MediaPlayPause { actions.playPause() }
    if key == Key.MediaPlay { actions.play() }
    if key == Key.MediaPause { actions.pause() }
    if key == Key.MediaRewind { actions.seek(false) }
    if key == Key.MediaFastForward { actions.seek(true) }
}

/// With the buttons up, keys move and press them; UP / DOWN hide them.
private func overButtons(_ key: Key, actions: PlayerKeyActions) {
    if key == Key.DirectionUp || key == Key.DirectionDown {
        actions.hide()
    } else {
        actions.show(.all)
    }
}

/// With the buttons hidden. False: a key with no use here.
private func overVideo(_ key: Key, actions: PlayerKeyActions) -> Bool {
    if key == Key.DirectionLeft || key == Key.DirectionRight {
        actions.seek(key == Key.DirectionRight)
        actions.show(.timeline)
    } else if [Key.DirectionCenter, Key.Enter, Key.NumPadEnter, Key.Spacebar].contains(key) {
        actions.playPause()
        actions.show(.all)
    } else if key == Key.DirectionUp || key == Key.DirectionDown {
        actions.show(.all)
    } else {
        return false
    }
    return true
}
