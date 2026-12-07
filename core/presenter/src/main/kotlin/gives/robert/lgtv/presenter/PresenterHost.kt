package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.navigation3.runtime.NavKey
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import gives.robert.lgtv.navigation.Navigator
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn

/**
 * Runs a presenter for one screen and exposes its state.
 *
 * Lifecycle: the presenter runs in [rememberCoroutineScope], which is cancelled when the
 * screen leaves composition (for example when Navigation 3 pops its entry). Nothing else
 * needs to be cleaned up. The presenter's state does not survive process death.
 */
class PresenterHost<E : UiEvent, S : UiState> internal constructor(
    val state: StateFlow<S>,
    private val events: Channel<E>,
) {
    /** Queues a UI event. Events are kept until the presenter reads them, so none are dropped. */
    fun send(event: E) {
        events.trySend(event)
    }
}

/**
 * Starts [presenter] for this screen. [navigator] is handed to its `present`, so the presenter
 * navigates itself: routes just pass on the one they were given.
 *
 * Pass [key] when the screen's key has arguments the presenter needs (`entry<ServerSelect> { key -> … }`);
 * the presenter reads it with `key<ServerSelect>()`.
 */
@Composable
fun <E : UiEvent, S : UiState> rememberPresenterHost(
    presenter: Presenter<E, S>,
    initial: S,
    navigator: Navigator,
    key: NavKey? = null,
): PresenterHost<E, S> {
    val scope = rememberCoroutineScope()
    // The back-stack entry's store. Molecule runs outside this composition (its locals don't
    // reach it), so a StatefulPresenter is handed the store directly.
    val retained = LocalRetainedStore.current
    return remember(presenter, navigator, retained, key) {
        (presenter as? StatefulPresenter<*, *, *>)?.let {
            it.retained = retained
            it.navKey = key
        }
        val events = Channel<E>(Channel.UNLIMITED)
        // Start from the last state shown (when coming back) so the first frame isn't [initial].
        val uiKey = "ui:${presenter::class.qualifiedName}"
        val start: S = retained?.get<S>(uiKey) ?: initial
        val state: StateFlow<S> = moleculeFlow(RecompositionMode.Immediate) {
            presenter.present(events.receiveAsFlow(), navigator)
        }
            .onEach { retained?.set(uiKey, it) }
            .stateIn(scope, SharingStarted.Eagerly, start)
        PresenterHost(state, events)
    }
}
