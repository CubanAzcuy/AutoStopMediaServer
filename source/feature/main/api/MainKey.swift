import SwiftMultiplatformNavigation

/// The tabs of the shell, in the bar's order. Search comes later, at the far end: a case here, its key in `MainTab.key` and in the shell's
/// `entryProvider`.
public enum MainTab: String, CaseIterable, Codable, Sendable { case home, movies, shows }

/// The signed-in part of the app: one bar (tabs, the account) over its own back stack of screens, opening on `tab`.
public struct Main: NavKey {
    public var tab: MainTab
    public init(tab: MainTab = .home) { self.tab = tab }
}
