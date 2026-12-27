import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// How to use: a screen under a `GlassTopBar` calls `TopBarFollowsList(its LazyListState)`
// (or `…Grid`, `…Column` for a `ScrollState`) next to its list; a `PosterGrid` does it itself.
// Whoever draws the bar provides `LocalTopBarScroll.provides(remember { TopBarScroll() })` over both; with none, the bar is always glass.
// The list that appeared last wins, so a tab change shows the new tab's, and each tab's kept scroll position gives its own value.

public let LocalTopBarScroll = compositionLocalOf { TopBarScroll?.none }

/// What has scrolled under the top bar. Read `amount` only while drawing: it follows the scroll without recomposing anything.
public final class TopBarScroll {
    private let lists = mutableStateOf([TopBarList]())

    public init() {}

    /// 0 (the list at its top, or no list) to 1 (all glass).
    public var amount: Float { lists.value.last?.amount() ?? 0 }

    func add(_ list: TopBarList) { lists.value.append(list) }

    func remove(_ id: ObjectIdentifier) { lists.value.removeAll { $0.id == id } }
}

/// One list under the bar.
struct TopBarList {
    let id: ObjectIdentifier
    let amount: () -> Float
}

/// The top bar fades its glass in as `list` scrolls.
@Composable
public func TopBarFollowsList(_ list: LazyListState) {
    TopBarRegisters(ObjectIdentifier(list)) {
        topBarGlass(firstItem: list.firstVisibleItemIndex, offset: Double(list.firstVisibleItemScrollOffset))
    }
}

/// The top bar fades its glass in as `grid` scrolls.
@Composable
public func TopBarFollowsGrid(_ grid: LazyGridState) {
    TopBarRegisters(ObjectIdentifier(grid)) {
        topBarGlass(firstItem: grid.firstVisibleItemIndex, offset: Double(grid.firstVisibleItemScrollOffset))
    }
}

/// The top bar fades its glass in as `column` scrolls.
@Composable
public func TopBarFollowsColumn(_ column: ScrollState) {
    TopBarRegisters(ObjectIdentifier(column)) { topBarGlass(firstItem: 0, offset: Double(column.value)) }
}

@Composable
private func TopBarRegisters(_ id: ObjectIdentifier, amount: @escaping () -> Float) {
    let scroll = LocalTopBarScroll.current
    DisposableEffect(id, scroll.map { ObjectIdentifier($0) }) {
        scroll?.add(TopBarList(id: id, amount: amount))
        return { scroll?.remove(id) }
    }
}
