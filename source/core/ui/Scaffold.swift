import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// Scaffold and top app bars with the same names and shape as phone Material 3, for the TV style.
// Differences from Material 3:
// - The bar sits inside the TV-safe area (`TvSafeArea`); there are no scroll behaviours.
// - The bar is `TopAppBarDefaults.height` tall, the toggle group's full height, so tabs fit in it.
// - It draws nothing behind itself: the page's glass background shows through.
// - On a Mac a bar stands on the line of the window's buttons, right of them (`windowButtonsLine`).
// In a window worked by touch or a mouse the sides are the window's (`screenSidePadding`) and the
// bar stays clear of the status bar.

/// The TV overscan-safe margins: keep content and controls inside these.
public enum TvSafeArea {
    public static let top: CGFloat = 27
    public static let bottom: CGFloat = 27
    public static let horizontal: CGFloat = 48
}

public enum TopAppBarDefaults {
    /// The bar's own height, under the space above it. Matches ToggleGroup (44 of glass and 4 of
    /// padding each side).
    public static let height: CGFloat = 52
    /// Space between the bar's actions.
    public static let actionSpacing: CGFloat = 12
    /// Space above the bar: half the TV-safe top margin (the full margin was too much on screen).
    public static let topPadding: CGFloat = 14
    /// Space between the bar and the content under it (part of the Scaffold's top padding).
    public static let contentGap: CGFloat = 12
}

private enum ScaffoldSlot: Hashable { case topBar, content }

/// Lays out `topBar` over `content`, like phone Material 3's Scaffold.
///
/// `content` fills the whole screen and gets the insets that keep it clear of the bar and inside
/// the TV-safe area; apply them (`Modifier.padding`), or ignore the top one to let a list scroll
/// under the glass bar. With no top bar, the insets are just the safe area.
@Composable
public func Scaffold(
    modifier: Modifier = .empty,
    topBar: @escaping () -> Void = {},
    content: @escaping (EdgeInsets) -> Void,
) {
    let side = screenSidePadding()
    SubcomposeLayout(modifier) { scope, constraints in
        let loose = Constraints(minW: 0, maxW: constraints.maxW, minH: 0, maxH: constraints.maxH)
        let bar = scope.subcompose(ScaffoldSlot.topBar) { topBar() }.map { $0.measure(loose) }
        let barHeight = bar.map(\.height).max() ?? 0
        // Clear of the bar, plus a gap so content doesn't butt against it.
        let insets = EdgeInsets(
            left: side,
            top: barHeight > 0 ? barHeight + TopAppBarDefaults.contentGap : TvSafeArea.top,
            right: side,
            bottom: TvSafeArea.bottom,
        )
        let body = scope.subcompose(ScaffoldSlot.content) { content(insets) }
            .map { $0.measure(constraints) }
        let width = constraints.maxW.isFinite ? constraints.maxW : body.map(\.width).max() ?? 0
        let height = constraints.maxH.isFinite ? constraints.maxH : body.map(\.height).max() ?? 0
        return scope.layout(width, height) { _ in
            for placeable in body { placeable.place(x: 0, y: 0) }
            // placed last, so it's above the content
            for placeable in bar { placeable.place(x: 0, y: 0) }
        }
    }
}

/// A top bar with three optional slots: `title` at the start (after an optional `navigationIcon`),
/// `center` in the middle, and `actions` at the end. All default to empty, so use only what the
/// screen needs.
@Composable
public func TopAppBar(
    modifier: Modifier = .empty,
    title: @escaping () -> Void = {},
    center: @escaping () -> Void = {},
    navigationIcon: @escaping () -> Void = {},
    actions: @escaping () -> Void = {},
) {
    let typography = LocalAppTypography.current
    BarFrame(modifier: modifier) {
        Row(Modifier.empty.align(.centerStart), spacing: 16, verticalAlignment: .center) {
            navigationIcon()
            ProvideTextStyle(typography.titleLarge) { title() }
        }
        Box(Modifier.empty.align(.center)) {
            ProvideTextStyle(typography.titleLarge) { center() }
        }
        BarActions(actions: actions)
    }
}

/// A top bar with `center` in the middle (any content, e.g. the main tabs) and `actions` at the
/// end, like phone Material 3's CenterAlignedTopAppBar. Every slot defaults to empty.
@Composable
public func CenterAlignedTopAppBar(
    modifier: Modifier = .empty,
    center: @escaping () -> Void = {},
    navigationIcon: @escaping () -> Void = {},
    actions: @escaping () -> Void = {},
) {
    let typography = LocalAppTypography.current
    BarFrame(modifier: modifier) {
        Box(Modifier.empty.align(.centerStart)) { navigationIcon() }
        Box(Modifier.empty.align(.center)) {
            ProvideTextStyle(typography.titleLarge) { center() }
        }
        BarActions(actions: actions)
    }
}

/// The settings gear for a bar's actions. Shows "Settings" beside it when focused.
@Composable
public func SettingsAction(
    hazeState: HazeState,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    HourGlassCircleButton(
        label: "Settings",
        hazeState: hazeState,
        onClick: onClick,
        modifier: modifier,
        labelBeforeIcon: true,
    ) {
        GearIcon()
    }
}

/// Where a top bar's contents stand. `CornerBackButton` uses it too, so Back is at one place with a
/// bar or without.
@Composable
func BarFrame(modifier: Modifier = .empty, content: @escaping () -> Void) {
    let side = screenSidePadding()
    if let line = windowButtonsLine() {
        // On the line of a Mac window's buttons, and right of them.
        Box(
            modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
                .padding(
                    start: max(side, windowButtonsInset().leading),
                    top: max((line - TopAppBarDefaults.height) / 2, 0),
                    end: side,
                )
                .height(TopAppBarDefaults.height)
        ) {
            content()
        }
    } else {
        Box(
            modifier
                .fillMaxWidth()
                .windowInsetsPadding(.statusBars)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(.horizontal))
                // Below a Mac window's buttons: only what the status bar inset hasn't taken
                // already.
                .windowInsetsPadding(WindowInsets(top: windowButtonsInset().top))
                .padding(start: side, top: TopAppBarDefaults.topPadding, end: side)
                .height(TopAppBarDefaults.height)
        ) {
            content()
        }
    }
}

/// Call it inside a `Box`: it sits at the box's end.
@Composable
private func BarActions(actions: @escaping () -> Void) {
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .centerEnd) {
        Row(spacing: TopAppBarDefaults.actionSpacing, verticalAlignment: .center) { actions() }
    }
}
