import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// How to use: a screen under a `GlassTopBar` calls `TopBarFollowsList(its LazyListState)` (or
// `…Grid`, `…Column` for a `ScrollState`) next to its list; a `PosterGrid` does it itself. Whoever
// draws the bar provides `LocalTopBarScroll.provides(remember { TopBarScroll() })` over both; with
// none, the bar is always glass. A page with a big title that scrolls away also sets `pageTitle`
// and puts `topBarTitleSource` on that title: the bar then shows the name. The list that appeared
// last wins, so a tab change shows the new tab's, and each tab's kept scroll position gives its own
// value.

/// Back and the air after it.
private let nameSideRoom: CGFloat = 52

public let LocalTopBarScroll = compositionLocalOf { TopBarScroll?.none }

/// What has scrolled under the top bar. Read `amount` only while drawing: it follows the scroll
/// without recomposing anything.
public final class TopBarScroll {
    private let lists = mutableStateOf([TopBarList]())
    private let name = mutableStateOf(String?.none)
    private let titleFoot = mutableStateOf(Double?.none)
    private let barFoot = mutableStateOf(Double?.none)

    public init() {}

    /// 0 (the list at its top, or no list) to 1 (all glass).
    public var amount: Float { lists.value.last?.amount() ?? 0 }

    /// The name of the page, for the bar to show once the page's big title has gone under it.
    public var pageTitle: String? {
        get { name.value }
        set { name.value = newValue }
    }

    /// How much of `pageTitle` the bar shows, 0 to 1. Read it only while drawing.
    public var nameAmount: Float {
        topBarName(
            glass: amount,
            titleFoot: titleFoot.value,
            barFoot: barFoot.value,
            headerGone: lists.value.last?.headerGone() ?? false,
        )
    }

    /// Where the big title and the bar end, from the window's top.
    func titleEnds(at foot: Double) { titleFoot.value = foot }

    func barEnds(at foot: Double) { barFoot.value = foot }

    func add(_ list: TopBarList) { lists.value.append(list) }

    func remove(_ id: ObjectIdentifier) { lists.value.removeAll { $0.id == id } }
}

/// One list under the bar.
struct TopBarList {
    let id: ObjectIdentifier
    let amount: () -> Float
    /// Whether the list's first item, which holds a page's big title, has scrolled out.
    let headerGone: () -> Bool
}

// How far each kind of list has scrolled. Not composables: the bar calls them while it draws, so a
// scroll recomposes nothing.

private func isPastFirstItem(_ list: LazyListState) -> Bool { list.firstVisibleItemIndex > 0 }

private func listGlassAmount(_ list: LazyListState) -> Float {
    topBarGlass(
        firstItem: list.firstVisibleItemIndex,
        offset: Double(list.firstVisibleItemScrollOffset),
    )
}

private func gridGlassAmount(_ grid: LazyGridState) -> Float {
    topBarGlass(
        firstItem: grid.firstVisibleItemIndex,
        offset: Double(grid.firstVisibleItemScrollOffset),
    )
}

/// The top bar fades its glass in as `list` scrolls.
@Composable
public func TopBarFollowsList(_ list: LazyListState) {
    TopBarRegisters(ObjectIdentifier(list), headerGone: { isPastFirstItem(list) }) {
        listGlassAmount(list)
    }
}

/// The top bar fades its glass in as `grid` scrolls.
@Composable
public func TopBarFollowsGrid(_ grid: LazyGridState) {
    TopBarRegisters(ObjectIdentifier(grid)) { gridGlassAmount(grid) }
}

/// The top bar fades its glass in as `column` scrolls.
@Composable
public func TopBarFollowsColumn(_ column: ScrollState) {
    TopBarRegisters(ObjectIdentifier(column)) {
        topBarGlass(firstItem: 0, offset: Double(column.value))
    }
}

@Composable
private func TopBarRegisters(
    _ id: ObjectIdentifier,
    headerGone: @escaping () -> Bool = { false },
    amount: @escaping () -> Float,
) {
    let scroll = LocalTopBarScroll.current
    DisposableEffect(id, scroll.map { ObjectIdentifier($0) }) {
        scroll?.add(TopBarList(id: id, amount: amount, headerGone: headerGone))
        return { scroll?.remove(id) }
    }
}

extension Modifier {
    /// On a page's big title: tells `scroll` how far up it is, for the bar to show the page's name
    /// once it is under the bar.
    public __consuming func topBarTitleSource(_ scroll: TopBarScroll?) -> Modifier {
        onGloballyPositioned { coordinates in
            scroll?.titleEnds(at: Double(coordinates.positionInWindow.y + coordinates.size.height))
        }
    }

    /// On a bar's glass: where the bar ends.
    __consuming func topBarFoot(_ scroll: TopBarScroll?) -> Modifier {
        onGloballyPositioned { coordinates in
            scroll?.barEnds(at: Double(coordinates.positionInWindow.y + coordinates.size.height))
        }
    }
}

/// The page's name in the middle of a bar, one line, coming as the page's big title goes under the
/// bar. Put it in the box that holds the bar's Back: it leaves room for it at each side, and on a
/// Mac stands in the middle of the window.
@Composable
func TopBarName(_ scroll: TopBarScroll?, modifier: Modifier = .empty) {
    let colors = LocalGlassColors.current
    let style = LocalAppTypography.current.titleLarge
    // A Mac's bar starts right of the window's buttons: as much again at the end.
    let balance = max(windowButtonsInset().leading - screenSidePadding(), 0)
    if let scroll, let name = scroll.pageTitle {
        BasicText(
            name,
            modifier: modifier.padding(start: nameSideRoom, end: nameSideRoom + balance)
                .graphicsLayer { $0.alpha = CGFloat(scroll.nameAmount) },
            style: style.copy(color: colors.onGlass),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
}
