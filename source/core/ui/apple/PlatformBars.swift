import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

#if os(iOS)
import UIKit
#endif

// The app's bars on Apple platforms. On an iPhone, an iPad and a Mac they are the library's
// Cupertino ones; an Apple TV (and a Mac's tray) keeps the app's own, which each function here gets
// as `own`. `android/PlatformBars.swift` and `linux/PlatformBars.swift` have the same signatures.

#if os(iOS)

/// Under the scroll edges of the Cupertino bars, which fade the content into one colour: the dark
/// of the app's drawn background.
private let barGround = Color(0xFF14_102B)
/// The room between the Cupertino bars and the content at rest.
private let barAir: CGFloat = 8
/// The floating tab bar of iOS 26, as the library lays it out: its height, the air over it and how
/// far it stands in the home indicator's room.
private let floatingBarHeight: CGFloat = 62
private let floatingBarAir: CGFloat = 8
private let floatingBarSink: CGFloat = 13
/// The bar before iOS 26, without the home indicator's room.
private let classicBarHeight: CGFloat = 49
/// From the status bar to the avatar beside the top tabs: in line with the 44 high pill.
private let padAvatarTop: CGFloat = 4

/// The content under the bar over which its scroll edge is fully there, as the library has it.
private let edgeRange: CGFloat = 20
/// Longer than the cross-fade of a tab change, after which the new tab's list is the one
/// `TopBarScroll` reads.
private let tabSettleNanos: UInt64 = 300_000_000

private var navigationBarHeight: CGFloat { CupertinoMetrics.isGlass ? 54 : 44 }

/// The Cupertino components' look, for the whole app: the system's dark colours, over the app's
/// ground, tinted purple (before sign-in).
@Composable
func PlatformTheme(content: @escaping () -> Void) {
    var colors = LocalColorScheme.current
    colors.background = barGround
    ComposeTheme(colorScheme: colors) {
        PlatformAccent(palette: .purple, content: content)
    }
}

/// The Cupertino components' accent in `content`: that of the server whose colours these are.
@Composable
public func PlatformAccent(palette: GeometricPalette, content: @escaping () -> Void) {
    var colors = LocalColorScheme.current
    colors.tint = accentOf(palette)
    // White on Plex's amber is hard to read.
    colors.onTint = palette == .plex ? Color(0, 0, 0) : Color(1, 1, 1)
    ComposeTheme(colorScheme: colors, content: content)
}

/// The second of the palette's shape colours: Jellyfin's (and the app's) purple, Plex's amber.
private func accentOf(_ palette: GeometricPalette) -> Color {
    let rgb = palette.scenePalette.shapes[1]
    return Color(
        red: Int((rgb >> 16) & 0xFF),
        green: Int((rgb >> 8) & 0xFF),
        blue: Int(rgb & 0xFF),
    )
}

/// The phone style's bottom bar: the library's `TabView`, over the content. Its pages are empty:
/// the app's own stack keeps the screens.
@Composable
func PlatformTabBar(
    _ tabs: [TabItem],
    onClick: @escaping (TabItem) -> Void,
    modifier: Modifier = .empty,
    own: () -> Void,
) {
    TabView(selection: tabSelection(tabs, onClick: onClick), modifier: modifier.fillMaxSize()) {
        for tab in tabs {
            Tab(tab.label, systemImage: symbolOf(tab.icon)) {}
        }
    }
}

/// The room the content leaves at its bottom for the phone's tab bar; nil: the app's own bar's.
@Composable
func platformTabBarHeight() -> CGFloat? {
    let safeBottom = WindowInsets.navigationBars.bottom
    if !CupertinoMetrics.isGlass { return classicBarHeight + safeBottom }
    return floatingBarHeight + max(floatingBarAir, safeBottom - floatingBarSink) + floatingBarAir
}

/// The tabs at the top in the TV style: in a full-size iPad window the library's floating pill,
/// with `end` in line with it. A narrower window, a phone turned on its side and a Mac keep `own`,
/// the app's bar, its tabs a segmented control.
@Composable
public func PlatformTopTabs(
    _ tabs: [TabItem],
    onClick: @escaping (TabItem) -> Void,
    end: (() -> Void)? = nil,
    own: () -> Void,
) {
    let configuration = LocalConfiguration.current
    #if targetEnvironment(macCatalyst)
    let pill = false
    #else
    let pill =
        CupertinoMetrics.isGlass && configuration.horizontalSizeClass == .regular
        && configuration.verticalSizeClass == .regular
    #endif
    if pill {
        // The pill's frame paints its ground over the whole window: clear, for the app's content
        // under it.
        var colors = LocalColorScheme.current
        colors.background = Color(0, 0, 0, 0)
        ComposeTheme(colorScheme: colors) {
            TabView(selection: tabSelection(tabs, onClick: onClick)) {
                for tab in tabs {
                    Tab(tab.label, systemImage: symbolOf(tab.icon)) {}
                }
            }
        }
        let side = screenSidePadding()
        Box(Modifier.empty.fillMaxSize(), contentAlignment: .topEnd) {
            Box(
                Modifier.empty.windowInsetsPadding(.statusBars)
                    .padding(top: padAvatarTop, end: side)
            ) { end?() }
        }
    } else {
        own()
    }
}

/// The phone style's top bar: the library's navigation bar, clear at rest, its scroll edge coming
/// as content goes under it. It draws nothing here: it declares the title and `end` to the page's
/// bar. A pushed page gets the Cupertino back button where the screen has a `start`. A Mac has it
/// over the tabs only (`LocalSystemTopBar`).
@Composable
func PlatformTopBar(
    _ title: String,
    start: (() -> Void)?,
    end: (() -> Void)?,
    titleOnScroll: Bool,
    own: () -> Void,
) {
    if usesSystemTopBar() {
        CupertinoTopBar(title, start: start, end: end, titleOnScroll: titleOnScroll)
    } else {
        own()
    }
}

@Composable
private func usesSystemTopBar() -> Bool {
    #if targetEnvironment(macCatalyst)
    return LocalSystemTopBar.current
    #else
    return true
    #endif
}

/// The page's Cupertino bar, as `PlatformTopBar` declares it.
@Composable
private func CupertinoTopBar(
    _ title: String,
    start: (() -> Void)?,
    end: (() -> Void)?,
    titleOnScroll: Bool,
) {
    let barScroll = LocalTopBarScroll.current
    // A new title: until the new tab's list is the one under the bar, the amount is still the old
    // tab's, and its name would flash.
    let settled = remember(title) { mutableStateOf(false) }
    LaunchedEffect(title) { _ in
        try? await Task.sleep(nanoseconds: tabSettleNanos)
        if !Task.isCancelled { settled.value = true }
    }
    let nameShown = animateFloatState(settled.value ? 1 : 0)
    // A bar without a section's title shows the page's own name, as its big title goes under the
    // bar.
    let pageName = title.isEmpty ? barScroll?.pageTitle : nil
    let foot = Double(WindowInsets.systemBars.top + navigationBarHeight)
    SideEffect { if title.isEmpty { barScroll?.barEnds(at: foot) } }
    ToolbarItem(placement: .principal, sharedBackgroundVisibility: .hidden) {
        // `titleOnScroll`: the name comes as content goes under the bar.
        Box(
            Modifier.empty.graphicsLayer {
                $0.alpha =
                    pageName != nil
                    ? CGFloat(barScroll?.nameAmount ?? 0)
                    : !titleOnScroll
                        ? 1
                        : settled.value ? CGFloat((barScroll?.amount ?? 1) * nameShown.value) : 0
            }
        ) {
            Text(
                pageName ?? title,
                style: LocalTypography.current.headline,
                overflow: .ellipsis,
                maxLines: 1,
            )
        }
    }
    if let end {
        ToolbarItem(placement: .topBarTrailing, sharedBackgroundVisibility: .hidden) { end() }
    }
    NavigationBarBackButtonHidden(start == nil)
    ScrollEdgeFollowsTab(title)
}

/// The page keeps one count of what is under its bar, whichever tab is showing. After a tab change
/// this tells it, as a scroll would, what is under the bar in the tab now showing: else the edge of
/// the tab left behind stays.
@Composable
private func ScrollEdgeFollowsTab(_ title: String) {
    let dispatcher = remember { NestedScrollDispatcher() }
    let connection = remember { NoScrollConnection() }
    let scroll = LocalTopBarScroll.current
    LaunchedEffect(title) { _ in
        try? await Task.sleep(nanoseconds: tabSettleNanos)
        if Task.isCancelled { return }
        let under = CGFloat(scroll?.amount ?? 0) * edgeRange
        _ = dispatcher.dispatchPostScroll(
            consumed: CGPoint(x: 0, y: 1_000_000),
            available: .zero,
            source: .userInput,
        )
        _ = dispatcher.dispatchPostScroll(
            consumed: CGPoint(x: 0, y: -under),
            available: .zero,
            source: .userInput,
        )
    }
    Spacer(Modifier.empty.nestedScroll(connection, dispatcher: dispatcher))
}

private final class NoScrollConnection: NestedScrollConnection {}

/// The room the content leaves at its top for the phone's bar; nil: the app's own bar's.
@Composable
func platformTopBarHeight() -> CGFloat? {
    usesSystemTopBar() ? WindowInsets.systemBars.top + navigationBarHeight + barAir : nil
}

/// On the outermost part of a screen with a top bar: the library's page starts its content under
/// the bar, and this takes it back up to the top of the window, so it scrolls under the bar.
@Composable
public func underPlatformTopBar() -> Modifier {
    let system = usesSystemTopBar()
    let bar =
        LocalLayoutStyle.current == .phone && system
        ? WindowInsets.systemBars.top + navigationBarHeight : 0
    return Modifier.empty.layout { measurable, constraints in
        let placeable = measurable.measure(
            .fixed(width: constraints.maxW, height: constraints.maxH + bar)
        )
        return layout(constraints.maxW, constraints.maxH) { _ in placeable.place(x: 0, y: -bar) }
    }
}

private func tabSelection(_ tabs: [TabItem], onClick: @escaping (TabItem) -> Void) -> Binding<Int> {
    Binding(
        get: { tabs.firstIndex { $0.selected } ?? 0 },
        set: { index in if index < tabs.count { onClick(tabs[index]) } },
    )
}

/// The SF Symbol for a tab's icon.
private func symbolOf(_ icon: CircleIcon) -> String {
    switch icon {
        case .home: "house"
        case .movies: "film"
        case .shows: "tv"
        case .search: "magnifyingglass"
        case .settings: "gearshape"
        default: "person"
    }
}

#else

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
    own: () -> Void,
) {
    own()
}

@Composable
func platformTabBarHeight() -> CGFloat? { nil }

@Composable
public func PlatformTopTabs(
    _ tabs: [TabItem],
    onClick: @escaping (TabItem) -> Void,
    end: (() -> Void)? = nil,
    own: () -> Void,
) {
    own()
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

#endif

#if targetEnvironment(macCatalyst)
/// The width the close, minimise and zoom buttons take at the window's top left, with the room
/// after them.
private let macWindowButtonsWidth: CGFloat = 92
/// The strip at the window's top that the buttons stand in the middle of (the window has a unified
/// toolbar, as Xcode's and Safari's).
private let macToolbarHeight: CGFloat = 52
#endif

/// The room a Mac window's buttons take at its top left: what starts there goes right of `leading`
/// or below `top`. A window in full screen has no buttons, and `leading` is zero; the bar keeps its
/// line, so `top` stays. Zero everywhere else.
@Composable
public func windowButtonsInset() -> (leading: CGFloat, top: CGFloat) {
    #if targetEnvironment(macCatalyst)
    // The library's count is 0 in full screen. It counts only under `PassesTitleBarClicks`.
    return (macWindowButtons > 0 ? macWindowButtonsWidth : 0, macToolbarHeight)
    #else
    return (0, 0)
    #endif
}

/// `content` without scroll bars. Only Apple's devices draw them by themselves.
@Composable
public func WithoutScrollBars(content: @escaping () -> Void) {
    CompositionLocalProvider(LocalScrollIndicatorsEnabled.provides(false), content: content)
}

/// Call once beside the app's screens. A Mac window's title bar lies over the line of its buttons
/// and takes every click there; this hands the clicks on controls (up to 50 points high) on to the
/// app, and a press beside them still moves the window. Nothing elsewhere.
@Composable
public func PassesTitleBarClicks() {
    MacTitlebar()
}

/// On a Mac a screen's top bar stands on the line of the window's buttons: the height of that line,
/// from the window's top. Nil: the window has no such line, and a bar keeps its own place.
@Composable
public func windowButtonsLine() -> CGFloat? {
    #if targetEnvironment(macCatalyst)
    return macToolbarHeight
    #else
    return nil
    #endif
}
