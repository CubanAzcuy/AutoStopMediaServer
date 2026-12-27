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

/// The signed-in shell: `MainScreen`'s bar over its own back stack, which starts on the key's tab.
///
/// `entries` gives the screens shown inside, like the app's own entries, each made with the shell's navigator. `navigator` is the app's stack,
/// for everything that doesn't belong in the shell. `onOpenTitle` gets a `TitleDetails` or `TitlePlayer`; nil while nothing opens them,
/// and the shell then says so.
@Composable
public func MainRoute(_ presenters: Instantiator<MainPresenter>, key mainKey: Main, navigator: any Navigator,
                      onOpenTitle: ((any NavKey) -> Void)? = nil,
                      entries: @escaping (any Navigator) -> (AnyNavKey) -> NavEntry) {
    let keys = remember {
        let keys = NavKeyRegistry()             // to read a saved back stack
        keys.register(Home.self)
        keys.register(Movies.self)
        keys.register(Shows.self)
        keys.register(Search.self)
        return keys
    }
    let stack = rememberNavBackStack(keys: [AnyNavKey(mainKey.tab.key)], registry: keys)
    // Set by an OK on a title while there is no screen for it.
    let unbuilt = remember { mutableStateOf(false) }
    let shell = remember(ObjectIdentifier(stack)) {
        ShellNavigator(inner: stack, outer: navigator, onOpenTitle: onOpenTitle ?? { _ in unbuilt.value = true })
    }
    let screen = rememberPresenter { presenters.instantiate(mainKey) }.present(navigator: shell)

    // The bottom of the stack is the tab showing, however it got there: tell the presenter.
    let bottom = stack.keys.first
    LaunchedEffect(bottom) { _ in
        if let bottom, let tab = MainTab(key: bottom) { screen.eventSink(.tabShown(tab)) }
    }

    MainScreen(screen: screen) {
        if let session = screen.state.session {
            // What is under the bar belongs to this sign-in: another one starts empty.
            RetainedFor(session) {
                NavDisplay(backStack: stack, modifier: Modifier.empty.fillMaxSize(), onBack: { shell.back() },
                           entryDecorators: [rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()],
                           entryProvider: entries(shell))
            }
        }
    }
    if unbuilt.value {
        NoticeSheet(title: "Not built yet", message: "Details and playing are not in this version yet.",
                    onOk: { unbuilt.value = false })
    }
}
