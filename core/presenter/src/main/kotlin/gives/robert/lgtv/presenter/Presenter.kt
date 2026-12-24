package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.DefaultBinding
import gives.robert.lgtv.navigation.Navigator

/** Everything a screen shows: plain data, no lambdas. */
interface UiState

/** Everything a user (or the system) does on a screen. The UI sends these to the [Screen.eventSink]; it never changes state itself. */
interface UiEvent

/**
 * A Circuit style presenter: [present] is a @Composable that returns the current [Screen]. It runs
 * in the screen's own composition (see [rememberScreen]), so composition locals, the entry's
 * lifecycle and the entry's kept state all reach it.
 *
 * ```
 * @Composable
 * override fun present(key: NavKey?, navigator: Navigator): Screen<MoviesState, MoviesEvent> {
 *     var items by rememberRetained { mutableStateOf<List<MediaItem>?>(null) }
 *     StartedOnceEffect { items = library.fetchAll() }
 *
 *     val eventSink = rememberEventSink<MoviesEvent> { event -> … }
 *     return Screen(MoviesState(items), eventSink)
 * }
 * ```
 * Where things go:
 * - what the screen shows: [rememberRetained] (kept until the entry is popped);
 * - loads and watchers: [StartedOnceEffect], [StartedEffect], [WhileSetEffect];
 * - work a click starts that belongs to this screen: [rememberRetainedScope];
 * - saves that must finish even after Back: the repository's own session or app scope.
 *
 * Presenters are created by the Metro graph. Contribute one with:
 * ```
 * @ContributesIntoMap(AppScope::class)
 * @ClassKey(HomePresenter::class)
 * @Inject
 * class HomePresenter(...) : Presenter<HomeEvent, HomeState>
 * ```
 * and get it in a route with `rememberPresenter<HomePresenter>()`.
 */
@DefaultBinding<Presenter<*, *>>
interface Presenter<E : UiEvent, S : UiState> {
    /**
     * [key]: the screen's key, with its arguments, when the route passes it (`key as MovieDetails`).
     * [navigator] moves to other screens: react to an event with `navigator.push(Settings)`.
     * Tests pass a [gives.robert.lgtv.navigation.RecordingNavigator].
     */
    @Composable
    fun present(key: NavKey?, navigator: Navigator): Screen<S, E>
}
