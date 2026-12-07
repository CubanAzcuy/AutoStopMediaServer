package gives.robert.lgtv.feature.main.impl.main

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.navigation3.runtime.EntryProviderScope
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.feature.main.api.MainTab
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.rememberPresenter
import gives.robert.lgtv.presenter.rememberPresenterHost
import gives.robert.lgtv.presenter.rememberRetainedNavEntryDecorator
import kotlinx.coroutines.flow.filterNotNull

/**
 * The signed-in shell: [MainScreen]'s top bar over its own back stack, which starts on [tab]
 * (from the [gives.robert.lgtv.feature.main.api.Main] key).
 *
 * [entries] registers the screens shown inside, like AppNavigation's entries; each gets the
 * shell's navigator and Main's hazeState (the glass source behind them) to pass to its route. [inside] says which destinations belong in the shell
 * (the tabs by default; add detail pages here as they come); everything else goes to [navigator],
 * the app's stack.
 */
@Composable
fun MainRoute(
    navigator: Navigator,
    tab: MainTab = MainTab.Home,
    inside: (NavKey) -> Boolean = { it.isMainTab() },
    entries: EntryProviderScope<NavKey>.(shell: Navigator, hazeState: HazeState) -> Unit,
) {
    val stack = rememberNavBackStack(tab.key())
    val shell = remember(stack, navigator) { ShellNavigator(stack, navigator, inside) }

    val presenter = rememberPresenter<MainPresenter>()
    val host = rememberPresenterHost(presenter, initial = MainState(selected = tab.key()), navigator = shell)
    val state by host.state.collectAsState()

    // The bottom of the stack is the tab showing, however it got there: tell the presenter.
    LaunchedEffect(stack, host) {
        snapshotFlow { stack.firstOrNull() }.filterNotNull().collect { host.send(MainEvent.TabShown(it)) }
    }

    MainScreen(state = state) { hazeState ->
        NavDisplay(
            backStack = stack,
            onBack = shell::back,
            // Kept inside Main's own store: survives while Main is covered, dropped when it's popped.
            entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberRetainedNavEntryDecorator()),
            entryProvider = entryProvider { entries(shell, hazeState) },
        )
    }
}
