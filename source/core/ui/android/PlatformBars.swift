import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Android, Android TV: the app's own design everywhere. The signatures of
// `apple/PlatformBars.swift`.

@Composable
func PlatformTheme(content: @escaping () -> Void) {
    content()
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

/// `content` without scroll bars: there are none here to begin with.
@Composable
public func WithoutScrollBars(content: @escaping () -> Void) { content() }
