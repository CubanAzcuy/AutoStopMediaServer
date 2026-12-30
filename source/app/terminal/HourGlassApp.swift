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
        let navigator = remember { EntryNavigator(backStack, entry: entry, notices: parts.notices, refusal: parts.playing.refusal) }
        CompositionLocalProvider(LocalViewModelStoreOwner.provides(entry.retained)) {
            Box(Modifier.fillMaxSize()) {
                switch entry.key {
                case is Start: StartScreen(parts, navigator: navigator)
                case let serverAdd as ServerAdd: ServerAddScreen(parts, key: serverAdd, navigator: navigator, canLeave: !isFirst)
                case is Accounts: AccountsScreen(parts, navigator: navigator, canLeave: !isFirst)
                case let main as Main: BrowseScreen(parts, key: main, navigator: navigator)
                case let player as TitlePlayer: PlayerScreen(parts, key: player, navigator: navigator)
                default: NoScreen(parts, navigator: navigator, canLeave: !isFirst)
                }
            }
        }
    }
}

/// A key with no screen here. The navigator never opens one, so this shows only if the command is started at one.
@Composable
private func NoScreen(_ parts: HourGlassParts, navigator: any Navigator, canLeave: Bool) {
    Column(Modifier.fillMaxSize()) {
        Text("This screen is not in the terminal yet.", modifier: Modifier.weight(1))
        StatusLine(parts.notices, keys: canLeave ? "esc back" : "esc esc quit")
    }
    if !canLeave { QuitsOnSecondEscape(parts.notices) }
    BackHandler(enabled: canLeave) { navigator.back() }
}
