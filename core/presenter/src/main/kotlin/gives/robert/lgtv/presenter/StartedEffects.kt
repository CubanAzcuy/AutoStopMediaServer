package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.CoroutineScope

/*
 * LaunchedEffect follows the composition; these follow whether the screen is showing (started):
 * they stop when it's covered or the app goes to the background, and start again when it's back.
 * Navigation 3 gives every entry its own lifecycle, so covering one screen stops only that one's.
 */

/** Runs [block] every time the screen is shown (and again if [keys] change); cancelled when it isn't. */
@Composable
fun StartedEffect(vararg keys: Any?, block: suspend CoroutineScope.() -> Unit) {
    val latest by rememberUpdatedState(block)
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(owner, *keys) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) { latest() }
    }
}

/**
 * Runs [block] once per entry: after it has finished, coming back to the screen doesn't run it
 * again, until the entry is popped or [keys] change. Only a finished one counts: cut off half way
 * (the screen was covered), it runs again next time. To load again on purpose, pass a kept counter as a key.
 */
@Composable
fun StartedOnceEffect(vararg keys: Any?, block: suspend CoroutineScope.() -> Unit) {
    var finished by rememberRetained(*keys) { mutableStateOf(false) }
    if (finished) return
    StartedEffect(*keys) {
        if (!finished) {
            block()
            finished = true
        }
    }
}

/**
 * Runs [block] while the screen is shown and [value] isn't null: starts when it appears, starts over
 * when it changes, and is cancelled when it goes back to null.
 *
 * Setting [value] to null inside [block] cancels the rest of [block]: put what comes after in an
 * effect of its own.
 */
@Composable
fun <T : Any> WhileSetEffect(value: T?, vararg keys: Any?, block: suspend CoroutineScope.(T) -> Unit) {
    if (value == null) return
    StartedEffect(value, *keys) { block(value) }
}
