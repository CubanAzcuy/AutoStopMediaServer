import CoreNavigation
import CorePresenter
import CoreUI
import CoreUILogic
import FeatureAccountsApi
import FeatureAccountsImpl
import FeatureCommonSenseApi
import FeatureCommonSenseImpl
import FeatureDetailsImpl
import FeatureGalleryApi
import FeatureGalleryImpl
import FeatureHomeApi
import FeatureHomeImpl
import FeatureLibraryApi
import FeatureLibraryImpl
import FeatureMainApi
import FeatureMainImpl
import FeatureMusicApi
import FeatureMusicImpl
import FeaturePlayerImpl
import FeatureSearchApi
import FeatureSearchImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import FeatureSettingsApi
import FeatureSettingsImpl
import FeatureStartApi
import FeatureStartImpl
import SdkApi
import SdkSession
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

/// The whole app, the same on every platform: it puts the features together in the app's own look,
/// over one background. `startingAt` is the screen it opens on, which only Linux's screenshots
/// choose.
@Composable
public func App(_ component: AppComponent, startingAt first: AnyNavKey = AnyNavKey(Start())) {
    HourGlassTheme {
        PassesTitleBarClicks()
        TrimsPicturesWhenShort()
        KnowsWhatThisDevicePlays()
        CarriesOnCommonSenseSync(component: component)
        // No scroll bars anywhere: the rows and pages show by their content that they go on.
        WithoutScrollBars {
            SavedBoardStyle(component: component) {
                AppScreens(component: component, first: first)
            }
        }
    }
}

/// The loading board's look, as picked in Settings, for every screen in `content`.
@Composable
private func SavedBoardStyle(component: AppComponent, content: @escaping () -> Void) {
    let code = remember { mutableStateOf(String?.none) }
    StartedEffect(0) {
        for await saved in component.displaySettings.loadingStyle {
            guard !Task.isCancelled else { return }
            code.value = saved
        }
    }
    CompositionLocalProvider(LocalBoardStyle.provides(BoardStyle.from(code: code.value))) {
        content()
    }
}

/// A Common Sense sync the app was closed or left in the middle of carries on when its owner signs
/// in and when the app comes back to the front (the Kotlin app's background worker did that). It
/// never starts one.
@Composable
private func CarriesOnCommonSenseSync(component: AppComponent) {
    let graph = rememberSignedIn(component.signInManager)
    StartedEffect(graph.map { ObjectIdentifier($0) }) {
        if let graph { component.commonSenseProviders.commonSense(for: graph).sync.resume() }
    }
}

/// A screen that needs someone signed in. Restored after the app was stopped it comes back without
/// a session: the last one is signed in again; when there is none, or the session ended while it
/// showed, you pick on Accounts.
@Composable
private func SignedInScreen(
    _ signInManager: any SignInManager,
    navigator: any Navigator,
    content: @escaping () -> Void,
) {
    if rememberSignedIn(signInManager) != nil {
        content()
    } else {
        StartedEffect(0) {
            if signInManager.signedIn == nil, !(await signInManager.resumeLastSession()) {
                navigator.goTo(Accounts())
            }
        }
    }
}

/// A screen that can be the first one drawn: a browser that reloads the page, or is given its
/// address, restores the stack without a session. The last one is signed in again; when there is
/// none you pick on Accounts. A session that ended some other way while the screen showed is
/// whoever ended it's to deal with, so one that came with a session is drawn as before.
@Composable
private func RestoredScreen(
    _ signInManager: any SignInManager,
    navigator: any Navigator,
    content: @escaping () -> Void,
) {
    let cameSignedIn = remember { signInManager.signedIn != nil }
    if cameSignedIn || rememberSignedIn(signInManager) != nil {
        content()
    } else {
        StartedEffect(0) {
            if signInManager.signedIn == nil, !(await signInManager.resumeLastSession()) {
                navigator.goTo(Accounts())
            }
        }
    }
}

/// The settings show signed out too: the last session is only signed in again, if there is one to
/// resume.
@Composable
private func ResumingSession(_ signInManager: any SignInManager) {
    StartedEffect(0) {
        if signInManager.signedIn == nil { _ = await signInManager.resumeLastSession() }
    }
}

/// The back stack over the background. Each screen on it has its own saved and retained state,
/// which go when the screen does.
@Composable
private func AppScreens(component: AppComponent, first: AnyNavKey) {
    let keys = remember { savedKeys() }  // to read a saved back stack
    let backStack = rememberNavBackStack(keys: [first], registry: keys)
    let retained = rememberViewModelStoreNavEntryDecorator(viewModelStoreOwner: component.retained)
    let backdrop = remember { Backdrop() }

    PicksAccountWhenRejected(
        component.signInManager,
        navigator: navigator(backStack, for: Start()),
    )

    CompositionLocalProvider(LocalBackdrop.provides(backdrop)) {
        BackdropBackground { hazeState in
            CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
                NavDisplay(
                    backStack: backStack,
                    modifier: Modifier.empty.fillMaxSize(),
                    entryDecorators: [rememberSaveableStateHolderNavEntryDecorator(), retained],
                    // Short, and only to explain: one screen fades into the next.
                    transitionSpec: { _ in screenFade },
                    popTransitionSpec: { _ in screenFade },
                    predictivePopTransitionSpec: { _, _ in screenFade },
                    entryProvider: appEntries(component: component, backStack: backStack),
                )
            }
        }
    }
}

/// A server that rejects the token (401) ends the session under whatever screen shows, which would
/// be left blank: pick a user on Accounts instead. (Kotlin's `AppNavigation`.)
@Composable
private func PicksAccountWhenRejected(_ signInManager: any SignInManager, navigator: any Navigator)
{
    LaunchedEffect(runOnce) { _ in
        for await _ in signInManager.observeKickedOut() {
            guard !Task.isCancelled else { return }
            navigator.goTo(Accounts())
        }
    }
}

/// Every screen's key, so a saved back stack can be read.
private func savedKeys() -> NavKeyRegistry {
    let keys = NavKeyRegistry()
    keys.register(Start.self)
    keys.register(Accounts.self)
    keys.register(ServerAdd.self)
    keys.register(Main.self)
    keys.register(TitleDetails.self)
    keys.register(TitlePlayer.self)
    keys.register(GridSearch.self)
    keys.register(Settings.self)
    keys.register(Attributions.self)
    keys.register(ComponentGallery.self)
    keys.register(ComponentDemo.self)
    keys.register(ParentalControls.self)
    keys.register(CommonSenseLibrary.self)
    keys.register(Music.self)
    return keys
}

/// The screens on the app's own back stack.
private func appEntries(component: AppComponent, backStack: NavBackStack) -> (AnyNavKey) -> NavEntry
{
    entryProvider {
        accountEntries($0, component: component, backStack: backStack)
        titleEntries($0, component: component, backStack: backStack)
        settingsEntries($0, component: component, backStack: backStack)
    }
}

/// Signing in, and the shell.
private func accountEntries(
    _ entries: EntryProviderBuilder,
    component: AppComponent,
    backStack: NavBackStack,
) {
    entries.entry(Start.self) {
        StartRoute(component.startPresenter, navigator: navigator(backStack, for: $0))
    }
    entries.entry(Accounts.self) {
        AccountsRoute(
            component.accountsPresenter,
            navigator: navigator(backStack, for: $0),
            canLeave: backStack.keys.first != AnyNavKey($0),
        )
    }
    entries.entry(ServerAdd.self) {
        ServerAddRoute(
            key: $0,
            navigator: navigator(backStack, for: $0),
            presenters: component.serverAddPresenter,
            canLeave: backStack.keys.first != AnyNavKey($0),
        )
    }
    entries.entry(Main.self) { mainKey in
        // A title that's opened goes over the shell, on the app's own stack.
        MainRoute(
            component.mainPresenter,
            key: mainKey,
            navigator: navigator(backStack, for: mainKey),
            onOpenTitle: { navigator(backStack, for: mainKey).push($0) },
        ) { shell in
            shellEntries(component: component, shell: shell)
        }
    }
}

/// A title, its player, and what is found or played from the shell.
private func titleEntries(
    _ entries: EntryProviderBuilder,
    component: AppComponent,
    backStack: NavBackStack,
) {
    entries.entry(TitleDetails.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            TitleDetailsRoute(
                component.detailsPresenter,
                component.overviewPresenter,
                signInManager: component.signInManager,
                itemId: key.itemId,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(GridSearch.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            GridSearchRoute(
                component.gridSearchPresenter,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(TitlePlayer.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            PlayerRoute(
                component.playerPresenter,
                key: key,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(Music.self) { key in
        RestoredScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            MusicRoute(component.musicPresenter, navigator: navigator(backStack, for: key))
        }
    }
}

/// Settings, and what it opens.
private func settingsEntries(
    _ entries: EntryProviderBuilder,
    component: AppComponent,
    backStack: NavBackStack,
) {
    entries.entry(Settings.self) {
        ResumingSession(component.signInManager)
        SettingsRoute(component.settingsPresenter, navigator: navigator(backStack, for: $0))
    }
    entries.entry(Attributions.self) {
        AttributionsRoute(navigator: navigator(backStack, for: $0))
    }
    entries.entry(ComponentGallery.self) {
        ComponentGalleryRoute(navigator: navigator(backStack, for: $0))
    }
    entries.entry(ComponentDemo.self) {
        ComponentDemoRoute(key: $0, navigator: navigator(backStack, for: $0))
    }
    entries.entry(ParentalControls.self) { key in
        SignedInScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            ParentalRoute(
                component.parentalPresenter,
                navigator: navigator(backStack, for: key),
            )
        }
    }
    entries.entry(CommonSenseLibrary.self) { key in
        SignedInScreen(component.signInManager, navigator: navigator(backStack, for: key)) {
            CommonSenseRoute(
                component.commonSensePresenter,
                navigator: navigator(backStack, for: key),
            )
        }
    }
}

/// The screens under the shell's bar.
private func shellEntries(component: AppComponent, shell: any Navigator) -> (AnyNavKey) -> NavEntry
{
    entryProvider {
        $0.entry(Home.self) { _ in HomeRoute(component.homePresenter, navigator: shell) }
        $0.entry(Movies.self) { _ in
            LibraryRoute(component.libraryPresenter, type: .movies, navigator: shell)
        }
        $0.entry(Shows.self) { _ in
            LibraryRoute(component.libraryPresenter, type: .shows, navigator: shell)
        }
        $0.entry(Search.self) { _ in SearchRoute(component.searchPresenter, navigator: shell) }
    }
}

private var screenFade: ContentTransform {
    ContentTransform(
        targetContentEnter: fadeIn(animationSpec: .tween(durationMillis: 220)),
        initialContentExit: fadeOut(animationSpec: .tween(durationMillis: 150)),
    )
}

/// Each route gets a navigator of its own; its presenter decides where to go.
private func navigator(_ backStack: NavBackStack, for screen: some NavKey) -> BackStackNavigator {
    BackStackNavigator(backStack, screen: AnyNavKey(screen), hasTwoColumns: false) { _ in false }
}
