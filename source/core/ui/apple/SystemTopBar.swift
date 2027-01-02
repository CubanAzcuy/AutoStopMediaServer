import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime
#if os(iOS)
import UIKit
#endif

#if os(iOS)
// The top bar of the system's own navigation, on an iPhone, an iPad and a Mac.

/// The page's Cupertino bar, as `PlatformTopBar` declares it.
@Composable
func CupertinoTopBar(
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
        try? await Task.sleep(nanoseconds: systemTabSettleNanos)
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
        try? await Task.sleep(nanoseconds: systemTabSettleNanos)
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
    usesSystemTopBar() ? WindowInsets.systemBars.top + navigationBarHeight + systemBarAir : nil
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
#else

@Composable
func platformTopBarHeight() -> CGFloat? { nil }

@Composable
public func underPlatformTopBar() -> Modifier { .empty }
#endif
