import CoreNavigation
import SdkApi
import CoreUI
import FeatureAccountsApi
import FeatureAccountsImpl
import FeatureDetailsImpl
import FeatureHomeApi
import FeatureHomeImpl
import FeatureLibraryApi
import FeatureLibraryImpl
import FeatureMainApi
import FeatureMainImpl
import FeatureSearchApi
import FeatureSearchImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import FeatureStartApi
import FeatureStartImpl
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

/// Set to look at every reusable part on one page instead of the app. A debugging aid, off in the app as it is shipped.
private let showsGallery = false

/// The whole app, the same on every platform: it puts the features together in the app's own look, over one background. `startingAt` is the
/// screen it opens on, which only Linux's screenshots choose.
@Composable
public func App(_ component: AppComponent, startingAt first: AnyNavKey = AnyNavKey(Start())) {
    HourGlassTheme {
        if showsGallery {
            Gallery()
        } else {
            AppScreens(component: component, first: first)
        }
    }
}

/// The back stack over the background. Each screen on it has its own saved and retained state, which go when the screen does.
@Composable
private func AppScreens(component: AppComponent, first: AnyNavKey) {
    let keys = remember {
        let keys = NavKeyRegistry()             // to read a saved back stack
        keys.register(Start.self)
        keys.register(Accounts.self)
        keys.register(ServerAdd.self)
        keys.register(Main.self)
        keys.register(TitleDetails.self)
        keys.register(TitlePlayer.self)
        keys.register(GridSearch.self)
        return keys
    }
    let backStack = rememberNavBackStack(keys: [first], registry: keys)
    let retained = rememberViewModelStoreNavEntryDecorator(viewModelStoreOwner: component.retained)
    let backdrop = remember { Backdrop() }

    CompositionLocalProvider(LocalBackdrop.provides(backdrop)) {
        BackdropBackground { hazeState in
            CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
                NavDisplay(backStack: backStack, modifier: Modifier.empty.fillMaxSize(),
                           entryDecorators: [rememberSaveableStateHolderNavEntryDecorator(), retained],
                           // Short, and only to explain: one screen fades into the next.
                           transitionSpec: { _ in screenFade }, popTransitionSpec: { _ in screenFade },
                           predictivePopTransitionSpec: { _, _ in screenFade },
                           entryProvider: entryProvider {
                    $0.entry(Start.self) { StartRoute(component.startPresenter, navigator: navigator(backStack, for: $0)) }
                    $0.entry(Accounts.self) { AccountsRoute(component.accountsPresenter, navigator: navigator(backStack, for: $0)) }
                    $0.entry(ServerAdd.self) { ServerAddRoute(key: $0, navigator: navigator(backStack, for: $0), presenters: component.serverAddPresenter) }
                    $0.entry(Main.self) { mainKey in
                        // A title that's opened goes over the shell, on the app's own stack.
                        MainRoute(component.mainPresenter, key: mainKey, navigator: navigator(backStack, for: mainKey),
                                  onOpenTitle: { navigator(backStack, for: mainKey).push($0) }) { shell in
                            shellEntries(component: component, shell: shell)
                        }
                    }
                    $0.entry(TitleDetails.self) { key in
                        TitleDetailsRoute(component.detailsPresenter, component.overviewPresenter, signInManager: component.signInManager,
                                          itemId: key.itemId, navigator: navigator(backStack, for: key))
                    }
                    $0.entry(GridSearch.self) { key in
                        GridSearchRoute(component.gridSearchPresenter, navigator: navigator(backStack, for: key))
                    }
                    // PLACEHOLDER until the player is merged: replace this entry with the player's route.
                    $0.entry(TitlePlayer.self) { key in
                        NoticeSheet(title: "Not built yet", message: "Playing is not in this version yet.",
                                    onOk: { navigator(backStack, for: key).back() })
                    }
                })
            }
        }
    }
}

/// The screens under the shell's bar.
private func shellEntries(component: AppComponent, shell: any Navigator) -> (AnyNavKey) -> NavEntry {
    entryProvider {
        $0.entry(Home.self) { _ in HomeRoute(component.homePresenter, navigator: shell) }
        $0.entry(Movies.self) { _ in LibraryRoute(component.libraryPresenter, type: .movies, navigator: shell) }
        $0.entry(Shows.self) { _ in LibraryRoute(component.libraryPresenter, type: .shows, navigator: shell) }
        $0.entry(Search.self) { _ in SearchRoute(component.searchPresenter, navigator: shell) }
    }
}

private var screenFade: ContentTransform {
    ContentTransform(targetContentEnter: fadeIn(animationSpec: .tween(durationMillis: 220)),
                     initialContentExit: fadeOut(animationSpec: .tween(durationMillis: 150)))
}

/// Each route gets a navigator of its own; its presenter decides where to go.
private func navigator(_ backStack: NavBackStack, for screen: some NavKey) -> BackStackNavigator {
    BackStackNavigator(backStack, screen: AnyNavKey(screen), hasTwoColumns: false) { _ in false }
}
