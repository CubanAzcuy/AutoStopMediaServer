package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.navigation.Navigator
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * A [Presenter] built from three parts, with one internal state [T] in the middle:
 *
 * ```
 * screen events ──▶ onEvent ─┐
 * launch(key) { work } ──────┼──▶ updateInternal { copy(…) } ──▶ T ──▶ toUiState() ──▶ screen
 * whileSet({ it.x }) { … } ──┘
 * ```
 *
 * - [onEvent]: one screen event at a time, in order. Keep it quick: decide, update, and start or
 *   cancel work. Anything slow (network, delays, loops) goes in [PresenterScope.launch] so the next
 *   event isn't kept waiting.
 * - [onStart]: runs once when the screen opens. Register watchers ([PresenterScope.whileSet]) or
 *   start a first load here.
 * - [toUiState]: turns the internal state into what the screen sees. Runs whenever it changes.
 *
 * Internal state is what the presenter tracks (SDKs, half-finished work); the [UiState] is the
 * part the screen sees. [T] must be public (Kotlin won't let a public presenter's supertype name a
 * private type), so declare it as a nested `data class Internal` in the presenter.
 *
 * Everything runs on the main thread, taking turns whenever one part suspends (network calls,
 * delays), so no two parts change the state at the same instant. All work stops when the screen
 * leaves. Tests: [PresenterScope.updateInternal] runs on `Dispatchers.Main`, so set it with
 * `Dispatchers.setMain(UnconfinedTestDispatcher())`.
 */
abstract class StatefulPresenter<E : UiEvent, S : UiState, T>(private val initial: T) : Presenter<E, S> {

    /** The back-stack entry's store, set by [rememberPresenterHost]. Null in tests: state starts fresh. */
    internal var retained: RetainedStore? = null

    /**
     * The screen's key, with its arguments (e.g. `ServerSelect(baseUrl)`), set by [rememberPresenterHost]
     * when the route passes it. Read it in handlers with [PresenterScope.key]. Tests set it directly.
     */
    var navKey: NavKey? = null

    /**
     * Where [sink] sends. Swapped in [present] for the back-stack entry's kept channel, so callbacks
     * made by an earlier presenter for this screen (still in the kept UI state on the first frame
     * back) reach this one.
     */
    private var callbackEvents: Channel<E> = Channel(Channel.UNLIMITED)

    /**
     * Sends [E] to [onEvent], in the same ordered lane as the screen's events. For callbacks the UI
     * state carries, made **once** as properties so every state holds the same instances (and stays
     * `==`, so Compose can skip):
     * ```
     * private val onAddServerClick: () -> Unit = { sink(AddServerClicked) }
     * private val onSelectServerClick: (SavedServer) -> Unit = { sink(SelectServerClicked(it)) }
     *
     * override fun Internal.toUiState() = State(servers, onAddServerClick, onSelectServerClick)
     * ```
     * Pass data in as arguments rather than capturing it, or each state gets new lambdas.
     */
    protected val sink: (E) -> Unit = { event -> callbackEvents.trySend(event) }

    /** Handles one screen event. Quick: update state, launch or cancel work, navigate. */
    protected abstract suspend fun PresenterScope<T>.onEvent(event: E)

    /**
     * Runs each time the screen is shown, before any event: when it opens and again when you come
     * back to it (its work stopped while it was covered; the internal state was kept). Watchers
     * go here as is; one-time loads go in [PresenterScope.launchOnce].
     */
    protected open suspend fun PresenterScope<T>.onStart() {}

    /** The screen's state, made from the internal state. */
    protected abstract fun T.toUiState(): S

    @Composable
    final override fun present(events: Flow<E>, navigator: Navigator): S {
        // Kept in the back-stack entry's store when there is one, so a screen you come back to
        // starts from the state it was left in. onStart runs again either way (work was stopped
        // when the screen left), so it should pick up from the state rather than reset it.
        val retained = retained
        val state = remember(retained) {
            retained?.getOrPut("internal:${this::class.qualifiedName}") { MutableStateFlow(initial) }
                ?: MutableStateFlow(initial)
        }
        // Which launchOnce keys have finished, kept with the state so a finished load isn't redone.
        val finished = remember(retained) {
            retained?.getOrPut("once:${this::class.qualifiedName}") { mutableSetOf<Any>() } ?: mutableSetOf()
        }
        // The callbacks' lane, kept with the state (see callbackEvents).
        val callbacks = remember(retained) {
            val channel = retained?.getOrPut("sink:${this::class.qualifiedName}") { callbackEvents } ?: callbackEvents
            callbackEvents = channel
            channel
        }
        val internalState by state.collectAsState()

        LaunchedEffect(state) {
            val scope = PresenterScope(
                coroutineScope = this,
                state = state,
                navigator = navigator,
                navKey = navKey,
                finished = finished,
            )
            with(scope) { onStart() }
            // The event lane: one event at a time, in order, from the screen and from callbacks.
            merge(events, callbacks.receiveAsFlow()).collect { event -> with(scope) { onEvent(event) } }
        }

        return internalState.toUiState()
    }
}

/**
 * What a [StatefulPresenter]'s handlers can do: read and change the internal state, start and
 * stop background work, watch the state, and navigate. Lives as long as the screen.
 */
class PresenterScope<T> internal constructor(
    private val coroutineScope: CoroutineScope,
    private val state: MutableStateFlow<T>,
    val navigator: Navigator,
    /** The screen's key with its arguments, if the route passed it. Use [key] to read it typed. */
    val navKey: NavKey? = null,
    private val finished: MutableSet<Any> = mutableSetOf(),
) {

    private val jobs = mutableMapOf<Any, Job>()

    /** The current internal state. */
    val internalState: T get() = state.value

    /**
     * The screen's key as [K], for its arguments: `val baseUrl = key<ServerSelect>().baseUrl`.
     * Fails if the route didn't pass the key to [rememberPresenterHost], or it's another type.
     */
    inline fun <reified K : NavKey> key(): K =
        navKey as? K ?: error("This screen's key isn't a ${K::class.simpleName}: pass `key = key` to rememberPresenterHost in its route.")

    /**
     * Like [launch], but once per screen: after [block] has finished under [key], later calls
     * (coming back to the screen, which runs onStart again) do nothing and return null.
     *
     * Only a finished block counts. If the screen leaves while it's still running, it was
     * cancelled, so the next onStart runs it again; a half-done load is never taken as done.
     *
     * ```
     * override suspend fun PresenterScope<Internal>.onStart() {
     *     launchOnce(Work.Load) { load() }       // first time only
     *     whileSet({ it.challenge }) { poll(it) } // every time the screen shows
     * }
     * ```
     *
     * Kept with the internal state, so it's forgotten when the screen is popped. To load again
     * (a refresh), call [launch] with the same work.
     */
    fun launchOnce(key: Any, block: suspend PresenterScope<T>.() -> Unit): Job? {
        if (key in finished) return null
        return launch(key) {
            block()
            finished += key
        }
    }

    /**
     * Replaces the internal state with [transform] of the current one, on the main thread. Safe
     * from any lane or thread; each update sees the one before, so none are lost.
     */
    suspend fun updateInternal(transform: T.() -> T) {
        withContext(Dispatchers.Main.immediate) { state.update(transform) }
    }

    /**
     * Starts [block] in its own coroutine, so the caller (e.g. [StatefulPresenter.onEvent]) returns
     * at once. With a [key], a job already running under it is cancelled first, and [cancel] can
     * stop it. Without one it just runs until done (or the screen leaves).
     */
    fun launch(key: Any? = null, block: suspend PresenterScope<T>.() -> Unit): Job {
        if (key != null) jobs.remove(key)?.cancel()
        val job = coroutineScope.launch { block() }
        if (key != null) {
            jobs[key] = job
            job.invokeOnCompletion { if (jobs[key] === job) jobs.remove(key) }
        }
        return job
    }

    /** Stops the work started under [key], if it's running. */
    fun cancel(key: Any) {
        jobs.remove(key)?.cancel()
    }

    /**
     * Runs [block] while [select] of the internal state is non-null: starts it when the value
     * appears, cancels and restarts it when the value changes, and cancels it when it goes back to
     * null. Other parts of the state changing don't restart it.
     *
     * ```
     * whileSet({ it.challenge }) { challenge -> pollSignIn(challenge) }
     * ```
     */
    fun <V : Any> whileSet(select: (T) -> V?, block: suspend PresenterScope<T>.(V) -> Unit) {
        coroutineScope.launch {
            state
                .map(select)
                .distinctUntilChanged()
                .collectLatest { value -> if (value != null) block(value) }
        }
    }
}
