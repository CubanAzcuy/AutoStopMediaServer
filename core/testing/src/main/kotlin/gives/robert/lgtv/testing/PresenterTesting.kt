package gives.robert.lgtv.testing

import androidx.compose.runtime.withCompositionLocals
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.navigation3.runtime.NavKey
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.LocalRetainedStore
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.RetainedStore
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestCoroutineScheduler
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent

/**
 * The back-stack entry a presenter under test is in: shown to begin with. [cover] it with another
 * screen, [show] it again, or [pop] it. Collect [presenterFlow] twice with the same one to leave
 * the composition and come back.
 */
class TestEntry : LifecycleOwner {
    val store = RetainedStore()

    private val registry = LifecycleRegistry.createUnsafe(this).apply { currentState = Lifecycle.State.RESUMED }
    override val lifecycle: Lifecycle get() = registry

    fun cover() {
        registry.currentState = Lifecycle.State.CREATED
    }

    fun show() {
        registry.currentState = Lifecycle.State.RESUMED
    }

    fun pop() {
        cover()
        store.close()
    }
}

/**
 * Runs [presenter] with Molecule (no UI) in [entry], as its route would: every [Screen] it gives.
 * Its effects run on the main dispatcher, so set one: `Dispatchers.setMain(UnconfinedTestDispatcher())`.
 */
fun <E : UiEvent, S : UiState> presenterFlow(
    presenter: Presenter<E, S>,
    navigator: Navigator,
    key: NavKey? = null,
    entry: TestEntry = TestEntry(),
): Flow<Screen<S, E>> = moleculeFlow(RecompositionMode.Immediate) {
    withCompositionLocals(LocalLifecycleOwner provides entry, LocalRetainedStore provides entry.store) {
        presenter.present(key, navigator)
    }
}

/** A presenter running in the background of a test: its latest [state], and [send] for what the user does. */
class RunningPresenter<E : UiEvent, S : UiState> internal constructor(private val scheduler: TestCoroutineScheduler) {
    internal var latest: Screen<S, E>? = null

    val state: S get() = checkNotNull(latest) { "the presenter hasn't given a screen yet" }.state

    /** Sends [event] as the screen would, then lets everything it starts run (not delays). */
    fun send(event: E) {
        checkNotNull(latest).eventSink(event)
        scheduler.runCurrent()
    }
}

/** Starts [presenter] in this test's background and lets it load; see [presenterFlow]. */
fun <E : UiEvent, S : UiState> TestScope.runPresenter(
    presenter: Presenter<E, S>,
    navigator: Navigator,
    key: NavKey? = null,
    entry: TestEntry = TestEntry(),
): RunningPresenter<E, S> {
    val running = RunningPresenter<E, S>(testScheduler)
    backgroundScope.launch { presenterFlow(presenter, navigator, key, entry).collect { screen -> running.latest = screen } }
    testScheduler.runCurrent()
    return running
}

/** For a test that watches every state: `events(SearchClicked)` sends to the latest screen of [states]. */
class LatestSink<E : UiEvent> {
    internal var sink: ((E) -> Unit)? = null

    operator fun invoke(event: E) = checkNotNull(sink) { "the presenter hasn't given a screen yet" }(event)
}

/** Each state on its own, once per change; [events] sends to the screen it came with. */
fun <E : UiEvent, S : UiState> Flow<Screen<S, E>>.states(events: LatestSink<E> = LatestSink()): Flow<S> =
    onEach { screen -> events.sink = screen.eventSink }.map { screen -> screen.state }.distinctUntilChanged()
