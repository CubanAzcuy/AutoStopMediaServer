import FeatureMainApi
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

/// True where the system's Back walks through the tabs that were chosen, so the shell's own Back
/// leaves it to that.
let tabsAreKeptInHistory = true

/// Each tab chosen is a page of the browser's history, with an address of its own: Back and Forward
/// call `show`, as does a reload or an opened address.
@Composable
func KeepsTabInHistory(_ tab: MainTab, show: @escaping (MainTab) -> Void) {
    HistoryChoice(Main(tab: tab)) { show($0.tab) }
}
