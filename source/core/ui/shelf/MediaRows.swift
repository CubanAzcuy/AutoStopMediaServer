import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let focusedPanelShape = Shape.rounded(4)

/// A shelf of fewer titles than this wraps onto lines; this many or more make a row.
private let wrapBelow = 14

/// How many times a looping row's cards come round. It starts in the middle, further from either
/// end than anybody scrolls.
let loopRounds = 1000

/// A titled row of poster cards that runs off the side of the screen. In the TV style the focused
/// card widens to its wide picture with its title on glass and its badges in the corner; on TV the
/// row also loops round from `shelfLoopFrom` items. Elsewhere than on TV each card has its title
/// under it. Nothing for no `items`. `changesBackdrop`: focusing a card shows its picture as the
/// screen's background (Home); off where the background is already the page's own.
@Composable
public func PosterShelf(
    _ title: String,
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    changesBackdrop: Bool = true,
) {
    if !items.isEmpty {
        CardRow(
            title,
            items,
            kind: .poster,
            onClick: onClick,
            modifier: modifier,
            changesBackdrop: changesBackdrop,
        )
    }
}

/// A titled row of 16:9 cards, with progress: continue watching, next up.
@Composable
public func WideShelf(
    _ title: String,
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    changesBackdrop: Bool = true,
) {
    if !items.isEmpty {
        CardRow(
            title,
            items,
            kind: .wide,
            onClick: onClick,
            modifier: modifier,
            changesBackdrop: changesBackdrop,
        )
    }
}

/// A shelf of titles sized to how many there are: fewer than `wrapBelow` wrap onto as many lines as
/// they need (`WrappedShelf`); more are one row (`PosterShelf`, which on TV repeats its cards round
/// and round: right for a full shelf, odd for three).
@Composable
public func MediaShelf(
    _ title: String,
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    changesBackdrop: Bool = true,
) {
    if items.count < wrapBelow {
        WrappedShelf(
            title,
            items,
            onClick: onClick,
            modifier: modifier,
            changesBackdrop: changesBackdrop,
        )
    } else {
        PosterShelf(
            title,
            items,
            onClick: onClick,
            modifier: modifier,
            changesBackdrop: changesBackdrop,
        )
    }
}

/// A titled shelf whose cards wrap onto new lines, each once. For a few titles (see `MediaShelf`).
@Composable
public func WrappedShelf(
    _ title: String,
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    changesBackdrop: Bool = true,
) {
    if !items.isEmpty {
        WrappedCards(
            title,
            items,
            onClick: onClick,
            modifier: modifier,
            changesBackdrop: changesBackdrop,
        )
    }
}

@Composable
private func WrappedCards(
    _ title: String,
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    changesBackdrop: Bool,
) {
    let size = posterCardSize(device: LocalDeviceKind.current, window: LocalWindowClass.current)
    let side = screenSidePadding()
    let spot = rememberShelfSpot()
    // Once for the shelf, not in every card.
    let ink = rememberOnBackgroundColor()
    let shown = remember(items) { items.oncePerTitle() }
    // The card to go back to, read once, as the shelf comes on screen.
    let returnId = remember { spot.openedId }
    LaunchedEffect(runOnce) { _ in
        guard shown.contains(where: { $0.id == returnId }) else { return }
        if await spot.requester.requestWhenReady() {
            _ = spot.requester.requestFocus()  // past focusRestorer, see rememberReturnCard
            spot.openedId = nil
        }
    }
    Column(modifier.fillMaxWidth()) {
        ShelfTitle(title, sideGap: side)
        FlowRow(
            Modifier.empty.fillMaxWidth().padding(horizontal: side).shelfFocus(spot),
            horizontalArrangement: .spacedBy(8),
            verticalArrangement: .spacedBy(16),
        ) {
            for (index, item) in shown.enumerated() {
                key(item.id) {
                    ShelfItem(
                        item,
                        kind: .poster,
                        size: size,
                        ink: ink,
                        spot: spot,
                        index: index,
                        isReturn: item.id == returnId,
                        changesBackdrop: changesBackdrop,
                        onClick: {
                            spot.openedId = item.id
                            onClick(item)
                        },
                    )
                }
            }
        }
    }
}

enum ShelfKind: Equatable { case poster, wide }

@Composable
private func CardRow(
    _ title: String,
    _ items: [ShelfCard],
    kind: ShelfKind,
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    changesBackdrop: Bool,
) {
    let device = LocalDeviceKind.current
    let window = LocalWindowClass.current
    let size =
        kind == .poster
        ? posterCardSize(device: device, window: window)
        : wideCardSize(device: device, window: window)
    let side = screenSidePadding()
    let loops = shelfLoops(device: device, count: items.count)
    // The ids are the keys of a row that doesn't loop, so none may be there twice.
    let shown = remember(items, loops) { loops ? items : items.oncePerTitle() }
    let ids = remember(items, loops) { shown.map(\.id) }
    let spot = rememberShelfSpot()
    // Once for the row, not in every card.
    let ink = rememberOnBackgroundColor()
    let listState = rememberRowState(items.count, loops: loops, ids: ids, spot: spot)
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: loops)
    let row = RowLook(
        kind: kind,
        size: size,
        ink: ink,
        spot: spot,
        changesBackdrop: changesBackdrop,
    )
    Column(modifier.fillMaxWidth()) {
        ShelfTitle(title, sideGap: side)
        // The focused card's leading edge lines up with the title, and the card before it peeks in.
        // Without it TV stops it 30% across.
        CompositionLocalProvider(LocalBringIntoViewSpec.provides(peekOnFocus(side))) {
            RestsHoverWhileScrolling(listState, scrolling: { listState.isScrollInProgress }) {
                LazyRow(
                    Modifier.empty.fillMaxWidth().shelfFocus(spot),
                    state: listState,
                    contentPadding: EdgeInsets(left: side, top: 6, right: side, bottom: 6),
                    horizontalArrangement: .spacedBy(device == .tv ? 8 : 10),
                    // A swipe ends with a card's leading edge under the title.
                    flingBehavior: rememberRowSnap(listState),
                ) { list in
                    rowCards(list, shown, row: row, loops: loops, returnCard: returnCard) { item in
                        spot.openedId = item.id
                        onClick(item)
                    }
                }
            }
        }
    }
}

/// A looping row starts in the middle of a long range, on a multiple of the list. A new length
/// moves every card's index there, so it starts again, on the card focus was on.
@Composable
private func rememberRowState(_ count: Int, loops: Bool, ids: [String], spot: ShelfSpot)
    -> LazyListState
{
    let start =
        loops
        ? count * (loopRounds / 2) + max(ids.firstIndex(of: spot.focusedId ?? "") ?? 0, 0) : 0
    let loopedCount = loops ? count : 0
    return remember(loopedCount) { LazyListState(firstVisibleItemIndex: start) }
}

/// What every card of one row shares.
private struct RowLook {
    let kind: ShelfKind
    let size: CardSize
    let ink: ReadState<Color>
    let spot: ShelfSpot
    let changesBackdrop: Bool
}

/// The row's cards: round and round when it loops, else each once.
private func rowCards(
    _ list: LazyListScope,
    _ shown: [ShelfCard],
    row: RowLook,
    loops: Bool,
    returnCard: Int?,
    onClick: @escaping (ShelfCard) -> Void,
) {
    if loops {
        list.items(count: shown.count * loopRounds, contentType: { _ in "card" }) {
            virtualIndex in
            RowCard(
                shown[virtualIndex % shown.count],
                row: row,
                index: virtualIndex % shown.count,
                isReturn: virtualIndex == returnCard,
                onClick: onClick,
            )
        }
    } else {
        list.itemsIndexed(
            shown,
            key: { _, item in item.id },
            contentType: { _, _ in "card" },
        ) { index, item in
            RowCard(item, row: row, index: index, isReturn: index == returnCard, onClick: onClick)
        }
    }
}

@Composable
private func RowCard(
    _ item: ShelfCard,
    row: RowLook,
    index: Int,
    isReturn: Bool,
    onClick: @escaping (ShelfCard) -> Void,
) {
    ShelfItem(
        item,
        kind: row.kind,
        size: row.size,
        ink: row.ink,
        spot: row.spot,
        index: index,
        isReturn: isReturn,
        changesBackdrop: row.changesBackdrop,
        onClick: { onClick(item) },
    )
}
