import FeatureMainApi
import SwiftMultiplatformRuntime

/// False here: a tab is no page of its own, and Back from any of them leaves the shell.
let tabsAreKeptInHistory = false

@Composable
func KeepsTabInHistory(_ tab: MainTab, show: @escaping (MainTab) -> Void) {}
