import CoreNavigation
import FeatureAccountsApi
import FeatureMainApi
import FeatureServerAddApi
import FeatureStartApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The whole app in a terminal: the screen on top of the back stack, each with what it keeps while it is there.
@Composable
public func HourGlassTerminal(_ parts: HourGlassParts, startingAt first: any NavKey = Start()) {
    let backStack = remember { TerminalBackStack(first: first) }
    DisposableEffect(0) { { backStack.clear() } }
    let entry = backStack.top
    let isFirst = backStack.entries.count == 1
    key(entry.number) {
        let navigator = remember { EntryNavigator(backStack, entry: entry, notices: parts.notices) }
        CompositionLocalProvider(LocalViewModelStoreOwner.provides(entry.retained)) {
            Box(Modifier.fillMaxSize()) {
                switch entry.key {
                case is Start: StartScreen(parts, navigator: navigator)
                case let serverAdd as ServerAdd: ServerAddScreen(parts, key: serverAdd, navigator: navigator, canLeave: !isFirst)
                case is Accounts: AccountsScreen(parts, navigator: navigator, canLeave: !isFirst)
                case let main as Main: BrowseScreen(parts, key: main, navigator: navigator)
                default: Text("")
                }
            }
        }
    }
}
