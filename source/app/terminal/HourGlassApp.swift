import CoreTerminalUI
import FeatureStartApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The whole app in a terminal: the screen on top of the back stack, each with what it keeps while
/// it is there.
@Composable
public func HourGlassTerminal(
    _ wiring: TerminalWiring,
    modifier: Modifier = .empty,
    startingAt first: any NavKey = Start(),
) {
    let backStack = remember { TerminalBackStack(first: first) }
    DisposableEffect(0) { { backStack.clear() } }
    let entry = backStack.top
    let isFirst = backStack.entries.count == 1
    CompositionLocalProvider(LocalNotices.provides(wiring.notices)) {
        key(entry.number) {
            let navigator = remember {
                EntryNavigator(
                    backStack,
                    entry: entry,
                    notices: wiring.notices,
                    refusal: wiring.playing.refusal,
                )
            }
            CompositionLocalProvider(LocalViewModelStoreOwner.provides(entry.retained)) {
                Box(modifier.fillMaxSize()) {
                    TerminalEntry(wiring, key: entry.key, navigator: navigator, canLeave: !isFirst)
                }
            }
        }
    }
}
