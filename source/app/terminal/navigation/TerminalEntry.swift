import CoreNavigation
import FeatureAccountsApi
import FeatureAccountsImpl
import FeatureMainApi
import FeatureMainImpl
import FeaturePlayerImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import FeatureStartApi
import FeatureStartImpl
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// A navigation key as its feature's route, with what that route needs of the app. `canLeave`:
/// there is a screen under this one. To add a screen: write its route in its feature's `terminal`
/// folder, add its case here, and take its key out of `noticeInsteadOf`.
@Composable
func TerminalEntry(
    _ wiring: TerminalWiring,
    key: any NavKey,
    navigator: any Navigator,
    canLeave: Bool,
) {
    switch key {
        case is Start: StartRoute(wiring.start, navigator: navigator)
        case let serverAdd as ServerAdd:
            ServerAddRoute(
                wiring.serverAdd,
                key: serverAdd,
                navigator: navigator,
                canLeave: canLeave,
                openLink: { wiring.links.open($0) },
            )
        case is Accounts: AccountsRoute(wiring.accounts, navigator: navigator, canLeave: canLeave)
        case let main as Main:
            MainRoute(wiring.main, key: main, navigator: navigator) { tab, place, shell in
                TabList(wiring, tab: tab, place: place, navigator: shell)
            }
        case let player as TitlePlayer:
            PlayerRoute(wiring.player, key: player, playing: wiring.playing, navigator: navigator)
        default: NoScreen(navigator: navigator, canLeave: canLeave)
    }
}
