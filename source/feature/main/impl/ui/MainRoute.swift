import CoreNavigation
import CorePresenter
import CoreUI
import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
import FeatureSearchApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

/// A tab changes in place: a quick cross-fade, no slide and no scale, as it is no new screen.
private var tabFade: ContentTransform {
    ContentTransform(
        targetContentEnter: fadeIn(animationSpec: .tween(durationMillis: 150)),
        initialContentExit: fadeOut(animationSpec: .tween(durationMillis: 150)),
    )
}

/// The signed-in shell: `MainScreen`'s bar over its own back stack, which starts on the key's tab.
///
/// `entries` gives the screens shown inside, like the app's own entries, each made with the shell's
/// navigator. `navigator` is the app's stack, for everything that doesn't belong in the shell.
/// `onOpenTitle` gets a `TitleDetails` or `TitlePlayer`; nil while nothing opens them, and the
/// shell then says so.
@Composable
public func MainRoute(
    _ presenters: Instantiator<MainPresenter>,
    key mainKey: Main,
    navigator: any Navigator,
    modifier: Modifier = .empty,
    onOpenTitle: ((any NavKey) -> Void)? = nil,
    entries: @escaping (any Navigator) -> (AnyNavKey) -> NavEntry,
) {
    let keys = remember { tabKeys() }
    let stack = rememberNavBackStack(keys: [AnyNavKey(mainKey.tab.key)], registry: keys)
    // Set by an OK on a title while there is no screen for it.
    let unbuilt = remember { mutableStateOf(false) }
    let shell = remember(ObjectIdentifier(stack)) {
        ShellNavigator(
            inner: stack,
            outer: navigator,
            onOpenTitle: onOpenTitle ?? { _ in unbuilt.value = true },
        )
    }
    let screen = rememberPresenter { presenters.instantiate(mainKey) }.present(navigator: shell)

    // The bottom of the stack is the tab showing, however it got there: tell the presenter.
    let bottom = stack.keys.first
    KeepsTabInHistory(bottom.flatMap { MainTab(key: $0) } ?? mainKey.tab) {
        stack.setKeys([AnyNavKey($0.key)])
    }
    LaunchedEffect(bottom) { _ in
        if let bottom, let tab = MainTab(key: bottom) { screen.eventSink(.tabShown(tab)) }
    }

    MainScreen(screen: screen, modifier: modifier) {
        if let session = screen.state.session {
            // What is under the bar belongs to this sign-in: another one starts empty.
            RetainedFor(session) {
                TabStack(stack, shell: shell, entries: entries)
            }
        }
    }
    if unbuilt.value {
        NoticeSheet(
            title: "Not built yet",
            message: "Details and playing are not in this version yet.",
            onOk: { unbuilt.value = false },
        )
    }
}

/// To read a saved back stack.
private func tabKeys() -> NavKeyRegistry {
    let keys = NavKeyRegistry()
    keys.register(Home.self)
    keys.register(Movies.self)
    keys.register(Shows.self)
    keys.register(Search.self)
    return keys
}

/// The shell's own stack. It holds one tab at a time, so a tab that is left is popped; its state
/// (scroll, loaded list) is kept all the same, until the sign-in changes.
@Composable
private func TabStack(
    _ stack: NavBackStack,
    shell: ShellNavigator,
    entries: @escaping (any Navigator) -> (AnyNavKey) -> NavEntry,
) {
    let saved = rememberSaveableStateHolderNavEntryDecorator()
    let retained = rememberViewModelStoreNavEntryDecorator()
    let decorators = remember(ObjectIdentifier(saved), ObjectIdentifier(retained)) {
        [KeptOnPopNavEntryDecorator(saved), KeptOnPopNavEntryDecorator(retained)]
    }
    NavDisplay(
        backStack: stack,
        modifier: Modifier.empty.fillMaxSize(),
        onBack: { shell.back() },
        entryDecorators: decorators,
        transitionSpec: { _ in tabFade },
        popTransitionSpec: { _ in tabFade },
        predictivePopTransitionSpec: { _, _ in tabFade },
        entryProvider: entries(shell),
    )
}
