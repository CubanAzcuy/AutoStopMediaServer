package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState

/**
 * What a presenter gives its screen: the [state] to draw, and the [eventSink] for what the user
 * does on it. The state is only data (no lambdas), so two states with the same data are equal: Compose
 * can skip, and a test can compare whole states.
 *
 * ```
 * @Composable
 * fun StartScreen(screen: Screen<StartState, StartEvent>) {
 *     BootScreen(screen.state.lines, onOk = { screen.eventSink(StartEvent.Skip) })
 * }
 * ```
 */
@Immutable
data class Screen<out S : UiState, in E : UiEvent>(
    val state: S,
    val eventSink: (E) -> Unit = {},
)

/**
 * The sink for a presenter's [Screen]: one instance for as long as the screen is shown (so a new
 * state doesn't make every button look changed), always running the latest [onEvent].
 *
 * Read state inside [onEvent] from its `by` variables, not from values worked out while composing:
 * those are from the last composition.
 */
@Composable
fun <E : UiEvent> rememberEventSink(onEvent: (E) -> Unit): (E) -> Unit {
    val latest by rememberUpdatedState(onEvent)
    return remember { { event -> latest(event) } }
}
