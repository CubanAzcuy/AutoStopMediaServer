package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import dev.zacsweers.metro.DefaultBinding
import gives.robert.lgtv.navigation.Navigator
import kotlinx.coroutines.flow.Flow

/** Everything a screen shows. Immutable snapshots, produced by a presenter. */
interface UiState

/** Everything a user (or the system) does on a screen. The UI sends these; it never changes state itself. */
interface UiEvent

/**
 * Cash App / Circuit style presenter. [present] is a @Composable: it keeps state with
 * remember/mutableStateOf, reacts to [events] inside LaunchedEffect, and returns the
 * current [UiState]. It runs under Molecule, so it needs no ViewModel.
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
    @Composable
    /**
     * [navigator] moves to other screens: react to an event with `navigator.push(Settings)`.
     * Tests pass a [gives.robert.lgtv.navigation.RecordingNavigator].
     */
    fun present(events: Flow<E>, navigator: Navigator): S
}
