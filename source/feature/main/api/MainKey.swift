import SwiftMultiplatformNavigation

/// The tabs of the shell, in the bar's order. Search is last, at the far end.
public enum MainTab: String, CaseIterable, Codable, Sendable { case home, movies, shows, search }

/// The signed-in part of the app: one bar (tabs, the account) over its own back stack of screens,
/// opening on `tab`.
public struct Main: NavKey {
    public var tab: MainTab
    public init(tab: MainTab = .home) { self.tab = tab }
}
