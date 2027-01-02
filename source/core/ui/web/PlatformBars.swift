import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The browser: the app's own design everywhere, as on Linux. The signatures of
// `apple/PlatformBars.swift`.

/// The app's ground is dark whatever the system says, so what the web package draws itself (a
/// field's caret, a scroll bar) is dark too.
@Composable
func PlatformTheme(content: @escaping () -> Void) {
    ComposeTheme(colorScheme: .dark, darkColorScheme: .dark, content: content)
}

@Composable
public func PlatformAccent(palette: GeometricPalette, content: @escaping () -> Void) {
    content()
}

@Composable
func PlatformTabBar(
    _ tabs: [TabItem],
    onClick: @escaping (TabItem) -> Void,
    modifier: Modifier = .empty,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
func platformTabBarHeight() -> CGFloat? { nil }

@Composable
public func PlatformTopTabs(
    _ tabs: [TabItem],
    onClick: @escaping (TabItem) -> Void,
    modifier: Modifier = .empty,
    end: (() -> Void)? = nil,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
func PlatformTopBar(
    _ title: String,
    start: (() -> Void)?,
    end: (() -> Void)?,
    titleOnScroll: Bool,
    own: () -> Void,
) {
    own()
}

@Composable
func platformTopBarHeight() -> CGFloat? { nil }

@Composable
public func underPlatformTopBar() -> Modifier { .empty }

@Composable
public func windowButtonsInset() -> (leading: CGFloat, top: CGFloat) { (0, 0) }

@Composable
public func windowButtonsLine() -> CGFloat? { nil }

/// Only a Mac window's title bar takes clicks from the app's top bar.
@Composable
public func PassesTitleBarClicks() {}

/// `content` as it is: the browser draws the page's own bar, and rows show none.
@Composable
public func WithoutScrollBars(content: @escaping () -> Void) { content() }
