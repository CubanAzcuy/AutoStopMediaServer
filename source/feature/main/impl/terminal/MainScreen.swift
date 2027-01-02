import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The signed-in screen: the tabs and who is signed in at the top, then the list of the tab that
/// shows (`list`, which ends with the key line), and the keys that hold everywhere under the tabs.
/// A profile with the simple or the grid look has only Home in the app (`homeOnly`): here that is
/// the one list it opens on, and the other tabs are not named.
@Composable
func MainScreen(
    _ state: MainState,
    tab: BrowseTab,
    eventSink: EventSink<MainEvent>,
    modifier: Modifier = .empty,
    list: @escaping () -> Void,
) {
    Column(modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth(), spacing: 2) {
            for each in BrowseTab.allCases where !state.homeOnly || each == tab {
                key(each) {
                    Text(
                        each == tab ? "‹\(each.label)›" : " \(each.label) ",
                        style: each == tab ? .bold : .dim,
                    )
                }
            }
            Spacer(Modifier.weight(1))
            if let account = state.account {
                Text("\(account.name) · \(account.serverName)", style: .dim, maxLines: 1)
            }
        }
        if state.session != nil {
            key(tab) { list() }
        } else {
            Box(Modifier.weight(1))
            StatusLine(keys: mainKeyLine(tab, hasTabs: !state.homeOnly))
        }
    }
    Shortcut(.control("o"), "sign out") { eventSink(.signOutClicked) }
    Shortcut(.control("l"), "accounts") { eventSink(.switchAccountClicked) }
    QuitsOnSecondEscape()
}
