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

private enum ShelfKind: Equatable { case poster, wide }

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
    // A looping row starts in the middle of a long range, on a multiple of the list. A new length
    // moves every card's index there, so it starts again, on the card focus was on.
    let listState = rememberShelfState(
        loops ? items.count : 0,
        loops
            ? items.count * (loopRounds / 2)
                + max(ids.firstIndex(of: spot.focusedId ?? "") ?? 0, 0) : 0,
    )
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: loops)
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
                    if loops {
                        list.items(count: shown.count * loopRounds, contentType: { _ in "card" }) {
                            virtualIndex in
                            let item = shown[virtualIndex % shown.count]
                            ShelfItem(
                                item,
                                kind: kind,
                                size: size,
                                ink: ink,
                                spot: spot,
                                index: virtualIndex % shown.count,
                                isReturn: virtualIndex == returnCard,
                                changesBackdrop: changesBackdrop,
                                onClick: {
                                    spot.openedId = item.id
                                    onClick(item)
                                },
                            )
                        }
                    } else {
                        list.itemsIndexed(
                            shown,
                            key: { _, item in item.id },
                            contentType: { _, _ in "card" },
                        ) { index, item in
                            ShelfItem(
                                item,
                                kind: kind,
                                size: size,
                                ink: ink,
                                spot: spot,
                                index: index,
                                isReturn: index == returnCard,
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
    }
}

@Composable
private func rememberShelfState(_ loopedCount: Int, _ startIndex: Int) -> LazyListState {
    remember(loopedCount) { LazyListState(firstVisibleItemIndex: startIndex) }
}

/// One card of a shelf, with its caption under it where there is no remote.
@Composable
private func ShelfItem(
    _ item: ShelfCard,
    kind: ShelfKind,
    size: CardSize,
    ink: MutableState<Color>,
    spot: ShelfSpot,
    index: Int,
    isReturn: Bool,
    changesBackdrop: Bool,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    let lit = isLit(source)
    let television = LocalDeviceKind.current == .tv
    // In the TV style a focused poster widens to 16:9 at the row's height, its title on glass, as a
    // small spotlight.
    let widens = LocalLayoutStyle.current == .tv && kind == .poster
    let expanded = widens && lit
    let width = expanded ? size.height * 16 / 9 : size.width
    let picture = kind == .wide || expanded ? item.widePicture : item.posterUrl
    // Its own glass, like a spotlight card's: it blurs this card's picture.
    let cardHaze = remember { HazeState() }
    let cardFrame = rememberGlassFrame()
    let cardPicture = rememberRemoteBitmap(
        expanded && !liveGlassSupported ? item.widePicture : nil,
        width: 320,
        height: 180,
        forGlass: true,
    )
    if changesBackdrop {
        FollowsInBackdrop(
            id: item.id,
            imageUrl: item.posterUrl ?? item.widePicture,
            source: source,
        )
    }
    Column(Modifier.empty.width(CGFloat(width)), spacing: 6) {
        CardSurface(
            source: source,
            modifier: Modifier.empty.size(CGFloat(width), CGFloat(size.height))
                .cardFocus(
                    spot,
                    id: item.id,
                    index: index,
                    requester: isReturn ? spot.requester : spare,
                ),
            shape: posterShape,
            label: item.title,
            onClick: onClick,
            available: item.available,
        ) {
            RemoteImage(
                picture,
                contentDescription: item.title,
                modifier: Modifier.empty.fillMaxSize().glassSource(cardHaze)
                    .cardGlassFrame(cardFrame),
            )
            if let progress = item.shownProgress { ProgressStrip(progress) }
            if item.watched { WatchedMark() }
            if expanded {
                ProvideGlassBackground(cardPicture, frame: cardFrame) {
                    FocusedPanel(item, cardHaze: cardHaze, width: CGFloat(width))
                }
            } else if picture == nil && television {
                // No picture and no caption: the title stands in.
                BasicText(
                    item.title,
                    modifier: Modifier.empty.padding(6),
                    style: LocalAppTypography.current.bodySmall.copy(color: Color(1, 1, 1)),
                    overflow: .ellipsis,
                    maxLines: 3,
                )
            }
        }
        if !television || kind == .wide {
            // The widened card says its title on the picture.
            Caption(item.title, item.subtitle, ink: ink, shown: !expanded)
        }
    }
}

/// What a widened poster shows over its picture: its badges in the top corner, and its title on a
/// glass panel in the display font, as wide as the title up to 70% of the card.
@Composable
private func FocusedPanel(_ item: ShelfCard, cardHaze: HazeState, width: CGFloat) {
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let display = typography.displaySmall.copy(
        color: colors.onGlass,
        fontSize: .sp(typography.bodySmall.fontSize.value + 3),
        lineHeight: .sp(typography.bodySmall.lineHeight.value + 3),
    )
    // Left of the watched mark, and above the progress strip.
    Box(
        Modifier.empty.fillMaxSize().padding(top: 6, end: item.watched ? 32 : 6),
        contentAlignment: .topEnd,
    ) {
        MediaBadgeRow(item.badges, height: 14)
    }
    Box(
        Modifier.empty.fillMaxSize().padding(start: 6, bottom: item.shownProgress == nil ? 6 : 14),
        contentAlignment: .bottomStart,
    ) {
        HourGlassCard(
            hazeState: cardHaze,
            modifier: Modifier.empty.widthIn(max: width * 0.7),
            contentPadding: 6,
            blurRadius: 8,
            shape: focusedPanelShape,
            tint: colors.shade(0.4),
        ) {
            BasicText(item.title, style: display, overflow: .ellipsis, maxLines: 1)
        }
    }
}
