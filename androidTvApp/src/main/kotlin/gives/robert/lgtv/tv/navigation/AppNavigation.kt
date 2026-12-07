package gives.robert.lgtv.tv.navigation

import gives.robert.lgtv.navigation.BackStackNavigator
import gives.robert.lgtv.presenter.RetainedFor
import gives.robert.lgtv.feature.accounts.api.ParentalControls
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.feature.commonsense.api.CommonSenseLibrary
import gives.robert.lgtv.feature.commonsense.impl.CommonSenseRoute
import gives.robert.lgtv.feature.gallery.api.ComponentDemo
import gives.robert.lgtv.feature.gallery.api.ComponentGallery
import gives.robert.lgtv.feature.gallery.impl.ComponentDemoScreen
import gives.robert.lgtv.feature.gallery.impl.ComponentGalleryRoute
import gives.robert.lgtv.feature.gallery.impl.Demo
import gives.robert.lgtv.feature.home.api.Home
import gives.robert.lgtv.feature.home.impl.HomeRoute
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.moviedetails.api.MovieDetails
import gives.robert.lgtv.feature.moviedetails.api.TitleOverview
import gives.robert.lgtv.feature.movies.api.Movies
import gives.robert.lgtv.feature.movies.impl.MoviesRoute
import gives.robert.lgtv.feature.player.api.Player
import gives.robert.lgtv.feature.player.impl.PlayerRoute
import gives.robert.lgtv.feature.search.api.GridSearch
import gives.robert.lgtv.feature.search.api.Search
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.feature.serveradd.impl.ServerAddRoute
import gives.robert.lgtv.feature.serverselect.api.ServerSelect
import gives.robert.lgtv.feature.serverselect.impl.ServerSelectRoute
import gives.robert.lgtv.feature.settings.api.Attributions
import gives.robert.lgtv.feature.settings.api.Settings
import gives.robert.lgtv.feature.settings.impl.AttributionsRoute
import gives.robert.lgtv.feature.settings.impl.SettingsRoute
import gives.robert.lgtv.feature.shows.api.Shows
import gives.robert.lgtv.feature.shows.impl.ShowsRoute
import gives.robert.lgtv.feature.start.api.Start
import gives.robert.lgtv.feature.start.impl.StartRoute
import gives.robert.lgtv.presenter.LocalPresenterFactory
import gives.robert.lgtv.presenter.rememberRetainedNavEntryDecorator
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.tv.R
import gives.robert.lgtv.ui.glass.BackdropBackground
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieDetailsRoute
import gives.robert.lgtv.feature.moviedetails.impl.overview.TitleOverviewRoute
import gives.robert.lgtv.feature.accounts.impl.accounts.AccountsRoute
import gives.robert.lgtv.feature.accounts.impl.parental.ParentalRoute
import gives.robert.lgtv.feature.main.impl.main.MainRoute
import gives.robert.lgtv.feature.search.impl.gridsearch.GridSearchRoute
import gives.robert.lgtv.feature.search.impl.search.SearchRoute

/**
 * The app's screens. [signInManager] holds who's signed in: Main and the screens inside it come from the
 * signed-in user's graph, and a session the server rejects sends you back to that server's users.
 */
@Composable
fun AppNavigation(startDestination: NavKey, signInManager: SignInManager) {
    val backStack = rememberNavBackStack(startDestination)
    val app = remember(backStack) { BackStackNavigator(backStack) }

    // The server rejected the token (401): pick a user on that server again.
    LaunchedEffect(signInManager, app) {
        signInManager.kickedOut.collect { app.goTo(Accounts) }
    }

    NavDisplay(
        backStack = backStack,
        onBack = { app.back() },
        // Each screen keeps its presenter state while it's on the stack (see RetainedStore).
        entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberRetainedNavEntryDecorator()),
        entryProvider = entryProvider {
            // Each route gets the navigator; its presenter decides where to go.
            entry<Start> { StartRoute(navigator = app) }
            // Keys with arguments (deep links) go to the route, which hands them to the presenter.
            entry<ServerSelect> { key -> ServerSelectRoute(navigator = app, key = key) }
            entry<Accounts> { AccountsRoute(navigator = app) }
            entry<ServerAdd> { key -> ServerAddRoute(navigator = app, key = key) }
            entry<Settings> { SettingsRoute(navigator = app) }
            entry<Attributions> {
                val resources = LocalContext.current.resources
                // R.raw.aboutlibraries is generated at build time by the AboutLibraries plugin.
                AttributionsRoute(readLibrariesJson = {
                    resources.openRawResource(R.raw.aboutlibraries).bufferedReader()
                        .use { it.readText() }
                })
            }
            entry<ComponentGallery> { ComponentGalleryRoute(navigator = app) }
            entry<ComponentDemo> { key ->
                Demo.fromId(key.id)?.let { ComponentDemoScreen(it) }
            }
            // The signed-in shell: one top bar over its own stack. These screens open inside it;
            // their navigator is the shell's (tabs and browsing stay inside, the rest comes here).
            // Its presenters come from the signed-in user's graph, so they can inject the LibraryRepository.
            entry<Main> { main ->
                SignedIn(signInManager, app) {
                    MainRoute(navigator = app, tab = main.tab) { shell, hazeState ->
                        // Content only: Main draws the background, the tab bar and Settings. Each gets Main's hazeState for its glass.
                        entry<Home> { HomeRoute(navigator = shell, hazeState = hazeState) }
                        entry<Search> { SearchRoute(navigator = shell, hazeState = hazeState) }
                        entry<Movies> { MoviesRoute(navigator = shell, hazeState = hazeState) }
                        entry<Shows> { ShowsRoute(navigator = shell, hazeState = hazeState) }
                    }
                }
            }
            // A movie's details: full screen, over Main (Back returns to it as it was). Its own
            // background, following its picture; its presenter is from the signed-in user's graph.
            entry<MovieDetails> { key ->
                SignedIn(signInManager, app) {
                    BackdropBackground { hazeState -> MovieDetailsRoute(navigator = app, hazeState = hazeState, key = key) }
                }
            }
            // An age-limited sub account's overview of a title: the top of the page only.
            entry<TitleOverview> { key ->
                SignedIn(signInManager, app) {
                    BackdropBackground { hazeState -> TitleOverviewRoute(navigator = app, hazeState = hazeState, key = key) }
                }
            }
            // The grid look's search: full screen over Main; OK plays in its place.
            entry<GridSearch> {
                SignedIn(signInManager, app) {
                    BackdropBackground { hazeState -> GridSearchRoute(navigator = app, hazeState = hazeState) }
                }
            }
            // The signed-in user's PIN and sub accounts (from Settings).
            entry<ParentalControls> {
                SignedIn(signInManager, app) { ParentalRoute(navigator = app) }
            }
            // Common Sense for the owner's library: sync, and linking reviews by hand (from Settings).
            entry<CommonSenseLibrary> {
                SignedIn(signInManager, app) { CommonSenseRoute(navigator = app) }
            }
            // The player: full screen, black, over everything (Back returns to the details page).
            entry<Player> { key ->
                SignedIn(signInManager, app) { PlayerRoute(navigator = app, key = key) }
            }
        },
    )
}

/**
 * [content] as the signed-in user: their presenters (session-scoped, so they can inject the LibraryRepository).
 * Nobody signed in (e.g. the app was restored without a session): pick a user instead. A different
 * user (or sub account) is a different graph, so [content] starts over, kept state and all.
 */
@Composable
private fun SignedIn(signInManager: SignInManager, app: BackStackNavigator, content: @Composable () -> Unit) {
    val session by signInManager.signedIn.collectAsState()
    val graph = session
    if (graph == null) {
        // No session: the app was stopped in the background and this screen restored without
        // one. Sign the last user back in (this recomposes with their graph); nothing saved: Accounts.
        LaunchedEffect(Unit) { if (!signInManager.resumeLastSession()) app.goTo(Accounts) }
        return
    }
    key(graph) {
        // The screens' kept state is this session's: switching account never shows the last one's.
        RetainedFor(graph) {
            CompositionLocalProvider(LocalPresenterFactory provides graph.presenterFactory) {
                content()
            }
        }
    }
}
