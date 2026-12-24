package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.navigation.Navigator

/**
 * Runs [presenter] for this screen and gives its current [Screen]. It runs right here, in the
 * route's composition: the first frame is already the presenter's own, and its effects stop when
 * the screen leaves. (Tests run it with Molecule instead: see core/testing's `presenterFlow`.)
 *
 * Pass [key] when the screen's key has arguments the presenter needs (`entry<ServerSelect> { key -> … }`).
 */
@Composable
fun <E : UiEvent, S : UiState> rememberScreen(
    presenter: Presenter<E, S>,
    navigator: Navigator,
    key: NavKey? = null,
): Screen<S, E> = presenter.present(key, navigator)
