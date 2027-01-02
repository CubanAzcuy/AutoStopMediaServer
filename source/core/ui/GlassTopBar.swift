import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The bar's height, without the status bar over it.
private let topBarHeight: CGFloat = 52
/// Longer than the cross-fade of a tab change, after which the new tab's list is the one
/// `TopBarScroll` reads.
private let tabSettleNanos: UInt64 = 300_000_000
/// Between the bar and the first of the content.
private let topBarAir: CGFloat = 8

/// On a Mac, whether a `GlassTopBar` is the platform's. Only the shell with the tabs says so: every
/// screen with Back has the app's own bar there, in a window of any size, so that Back is at the
/// one place it has in a wide window.
public let LocalSystemTopBar = compositionLocalOf { false }

/// The room content has to leave at its top for a `GlassTopBar` drawn over it: the status bar, the
/// bar and a little air.
@Composable
public func glassTopBarHeight() -> CGFloat {
    platformTopBarHeight() ?? ownTopBarHeight()
}

@Composable
private func ownTopBarHeight() -> CGFloat {
    // On a Mac the bar is the line of the window's buttons, at the window's top.
    (windowButtonsLine() ?? topBarHeight + WindowInsets.statusBars.asPaddingValues().top)
        + topBarAir
}

/// The phone style's bar at the top: the platform's own (`PlatformTopBar`), else `OwnTopBar`. The
/// screen's outermost part takes `underPlatformTopBar()`.
@Composable
public func GlassTopBar(
    _ title: String,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    start: (() -> Void)? = nil,
    end: (() -> Void)? = nil,
    titleOnScroll: Bool = false,
) {
    PlatformTopBar(title, start: start, end: end, titleOnScroll: titleOnScroll) {
        OwnTopBar(
            title,
            hazeState: hazeState,
            modifier: modifier,
            start: start,
            end: end,
            titleOnScroll: titleOnScroll,
        )
    }
}

/// A name in the bar, and whether it shows only once content is under the bar.
private struct BarTitle: Hashable {
    let text: String
    let onScroll: Bool
}

/// The app's bar: a strip of glass over the status bar and the content that scrolls under it, the
/// section's `title` at the start (cross-fading when it changes), after `start` (a back button) if
/// any, and `end` (an avatar) at the end. Put it at the top of a `Box`, over the content, with the
/// same `HazeState` as a `GlassTabBar`. Under a `LocalTopBarScroll` it is clear while the list is
/// at its top, and the glass fades in as content scrolls under it. On a Mac it stands on the line
/// of the window's buttons, right of them.
@Composable
private func OwnTopBar(
    _ title: String,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    start: (() -> Void)?,
    end: (() -> Void)?,
    titleOnScroll: Bool,
) {
    let colors = LocalGlassColors.current
    let side = screenSidePadding()
    let line = windowButtonsLine()
    let leading = max(side, windowButtonsInset().leading)
    let absorbing = remember { MutableInteractionSource() }
    let scroll = LocalTopBarScroll.current
    let ink = rememberOnBackgroundColor()
    // Read only while drawing.
    let amount: () -> Float = { scroll?.amount ?? 1 }
    // A new title: until the new tab's list is the one under the bar, `amount` is still the old
    // tab's, and its name would flash.
    let settled = remember(title) { mutableStateOf(false) }
    LaunchedEffect(title) { _ in
        try? await Task.sleep(nanoseconds: tabSettleNanos)
        if !Task.isCancelled { settled.value = true }
    }
    let nameShown = animateFloatState(settled.value ? 1 : 0)
    Column(
        modifier
            .fillMaxWidth()
            .topBarFoot(scroll)
            .fadingGlass(
                hazeState,
                tint: colors.tint(colors.isDark ? 0.14 : 0.46),
                blurRadius: 24,
                amount: amount,
            )
            // Taps on the bar don't reach what is under it.
            .focusProperties { $0.canFocus = false }
            .clickable(interactionSource: absorbing, indication: nil, onClick: {})
            .then(line == nil ? Modifier.empty.windowInsetsPadding(.statusBars) : .empty)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
    ) {
        Box(
            Modifier.empty.fillMaxWidth().height(line ?? topBarHeight)
                .padding(start: leading, end: side),
            contentAlignment: .centerStart,
        ) {
            Row(horizontalArrangement: .spacedBy(10), verticalAlignment: .center) {
                start?()
                BarName(
                    BarTitle(text: title, onScroll: titleOnScroll),
                    // The background's own ink while the bar is clear.
                    color: { amount() < 0.5 ? ink.value : colors.onGlass },
                    alpha: { shown in
                        !shown.onScroll
                            ? 1
                            : shown.text == title && settled.value
                                ? CGFloat(amount() * nameShown.value) : 0
                    },
                )
            }
            // A page's own name (a bar without a section's title), as its big title goes under the
            // bar.
            if title.isEmpty { TopBarName(scroll, modifier: Modifier.empty.align(.center)) }
            if let end {
                Box(Modifier.empty.align(.centerEnd)) { end() }
            }
        }
        // A faint edge.
        Box(
            Modifier.empty.fillMaxWidth().height(0.5)
                .drawBehind { scope in scope.drawRect(Color(1, 1, 1, 0.14 * amount())) }
        ) {}
    }
}

/// The bar's name. `titleOnScroll`: the name comes with the glass, as content goes under the bar.
/// Each name keeps its own rule while the two cross-fade: one that was hidden must not show as it
/// leaves.
@Composable
private func BarName(
    _ title: BarTitle,
    color: @escaping () -> Color,
    alpha: @escaping (BarTitle) -> CGFloat,
) {
    let style = LocalAppTypography.current.titleLarge
    Crossfade(title, animationSpec: .tween(durationMillis: 220)) { shown in
        BasicText(
            shown.text,
            modifier: Modifier.empty.graphicsLayer { $0.alpha = alpha(shown) },
            style: style,
            overflow: .ellipsis,
            maxLines: 1,
            color: color,
        )
    }
}
