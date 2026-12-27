import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let spotlightShape = Shape.rounded(12)

/// How many times a looping row's cards come round. It starts in the middle, further from either end than anybody scrolls.
private let loopRounds = 1000

/// A big looping row of backdrop cards, the focused one in the middle: each with its title, facts and overview on a glass panel.
///
/// `initialFocus`: set while the starting (centre) card should take focus when it appears; it then calls `onInitialFocus`. Pass nil once
/// that's happened (e.g. coming back to the screen). Made to span the window's width: the cards centre on it.
@Composable
public func SpotlightRow(_ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier = .empty,
                         initialFocus: FocusRequester? = nil, onInitialFocus: @escaping () -> Void = {}) {
    if !items.isEmpty {
        SpotlightCards(items, onClick: onClick, modifier: modifier, initialFocus: initialFocus, onInitialFocus: onInitialFocus)
    }
}

@Composable
private func SpotlightCards(_ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier, initialFocus: FocusRequester?,
                            onInitialFocus: @escaping () -> Void) {
    let windowWidth = LocalWindowInfo.current.containerSize.width
    let size = spotlightCardSize(device: LocalDeviceKind.current, window: LocalWindowClass.current, windowWidth: Double(windowWidth))
    let loops = items.count > 1
    let initialIndex = loops ? items.count * (loopRounds / 2) : 0
    let spot = rememberShelfSpot()
    let ids = remember(items) { items.map(\.id) }
    // A new length moves every card's index: start again, on the card focus was on.
    let listState = rememberSpotlightState(items.count, initialIndex + max(ids.firstIndex(of: spot.focusedId ?? "") ?? 0, 0))
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: loops)
    // Padding: the starting card begins centred.
    let side = max((windowWidth - CGFloat(size.width)) / 2, 0)
    // Each card focus moves to scrolls to the centre. Only this row.
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(centerOnFocus)) {
        LazyRow(modifier.fillMaxWidth().height(CGFloat(size.height) + 8).shelfFocus(spot), state: listState,
                contentPadding: EdgeInsets(left: side, top: 4, right: side, bottom: 4),
                // Closer on a phone, where the card is as wide as the content: more of its neighbours shows.
                horizontalArrangement: .spacedBy(LocalLayoutStyle.current == .phone ? 8 : 12)) { list in
            list.items(count: items.count * (loops ? loopRounds : 1), contentType: { _ in "spotlight" }) { virtualIndex in
                let item = items[virtualIndex % items.count]
                // Only the starting (centre) card gets the requester; it's the one focused on load.
                SpotlightCard(item, size: size, spot: spot, index: virtualIndex % items.count, isReturn: virtualIndex == returnCard,
                              initialFocus: virtualIndex == initialIndex ? initialFocus : nil, onInitialFocus: onInitialFocus,
                              onClick: {
                                  spot.openedId = item.id
                                  onClick(item)
                              })
            }
        }
    }
}

/// The spotlight's list state, made again when the number of cards changes.
@Composable
private func rememberSpotlightState(_ count: Int, _ startIndex: Int) -> LazyListState {
    remember(count) { LazyListState(firstVisibleItemIndex: startIndex) }
}

/// One spotlight card: the backdrop, and its title, facts and overview on a glass panel. It grows no bigger when focused; the white edge
/// shows it.
@Composable
private func SpotlightCard(_ item: ShelfCard, size: CardSize, spot: ShelfSpot, index: Int, isReturn: Bool, initialFocus: FocusRequester?,
                           onInitialFocus: @escaping () -> Void, onClick: @escaping () -> Void) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    // The card's own glass source: the title panel blurs this card's picture, not the screen's background behind the whole row.
    let cardHaze = remember { HazeState() }
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let compact = LocalLayoutStyle.current == .phone
    let ink = colors.onGlass
    let picture = item.backdropUrl ?? item.wideUrl
    // Given a requester, this card takes focus once it's on screen.
    LaunchedEffect(initialFocus.map(ObjectIdentifier.init)) { _ in
        if let initialFocus, await initialFocus.requestWhenReady() { onInitialFocus() }
    }
    FollowsInBackdrop(id: item.id, imageUrl: item.widePicture, source: source)
    CardSurface(source: source,
                modifier: Modifier.empty.focusRequester(initialFocus ?? spare)
                    .size(CGFloat(size.width), CGFloat(size.height))
                    .cardFocus(spot, id: item.id, index: index, requester: isReturn ? spot.requester : FocusRequester.Default),
                shape: spotlightShape, label: item.title, onClick: onClick, liftedScale: 1) {
        RemoteImage(picture, contentDescription: item.title, modifier: Modifier.empty.fillMaxSize().glassSource(cardHaze))
        Box(Modifier.empty.fillMaxSize().padding(8), contentAlignment: .bottomStart) {
            Column(Modifier.empty.fillMaxWidth(compact ? 0.92 : 0.7)
                .clip(.rounded(8))
                .hourGlass(cardHaze, shape: .rounded(8), tint: colors.shade(0.4))
                .padding(compact ? 10 : 16), spacing: 4) {
                BasicText(item.title, style: (compact ? typography.headlineSmall : typography.displaySmall).copy(color: ink),
                          overflow: .ellipsis, maxLines: 1)
                if let facts = item.facts {
                    BasicText(facts, style: typography.labelMedium.copy(color: ink), overflow: .ellipsis, maxLines: 1)
                }
                if let overview = item.overview {
                    BasicText(overview, style: typography.bodyMedium.copy(color: ink), overflow: .ellipsis, maxLines: compact ? 2 : 3)
                }
            }
        }
        if let progress = item.shownProgress { ProgressStrip(progress) }
    }
}

/// A titled row of poster cards that runs off the side of the screen. On TV it loops round from `shelfLoopFrom` items and the focused card
/// widens to its wide picture with its title on glass; elsewhere each card has its title under it. Nothing for no `items`.
/// `changesBackdrop`: focusing a card shows its picture as the screen's background (Home); off where the background is already the page's own.
@Composable
public func PosterShelf(_ title: String, _ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier = .empty,
                        changesBackdrop: Bool = true) {
    if !items.isEmpty {
        CardRow(title, items, kind: .poster, onClick: onClick, modifier: modifier, changesBackdrop: changesBackdrop)
    }
}

/// A titled row of 16:9 cards, with progress: continue watching, next up.
@Composable
public func WideShelf(_ title: String, _ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier = .empty,
                      changesBackdrop: Bool = true) {
    if !items.isEmpty {
        CardRow(title, items, kind: .wide, onClick: onClick, modifier: modifier, changesBackdrop: changesBackdrop)
    }
}

private enum ShelfKind: Equatable { case poster, wide }

@Composable
private func CardRow(_ title: String, _ items: [ShelfCard], kind: ShelfKind, onClick: @escaping (ShelfCard) -> Void, modifier: Modifier,
                     changesBackdrop: Bool) {
    let device = LocalDeviceKind.current
    let window = LocalWindowClass.current
    let size = kind == .poster ? posterCardSize(device: device, window: window) : wideCardSize(device: device, window: window)
    let side = screenSidePadding()
    let loops = shelfLoops(device: device, count: items.count)
    // The ids are the keys of a row that doesn't loop, so none may be there twice.
    let shown = remember(items, loops) { loops ? items : items.oncePerTitle() }
    let ids = remember(items, loops) { shown.map(\.id) }
    let spot = rememberShelfSpot()
    // A looping row starts in the middle of a long range, on a multiple of the list. A new length moves every card's index there, so it
    // starts again, on the card focus was on.
    let listState = rememberShelfState(loops ? items.count : 0, loops ? items.count * (loopRounds / 2) + max(ids.firstIndex(of: spot.focusedId ?? "") ?? 0, 0) : 0)
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: loops)
    Column(modifier.fillMaxWidth()) {
        ShelfTitle(title, sideGap: side)
        // The focused card's leading edge lines up with the title, and the card before it peeks in. Without it TV stops it 30% across.
        CompositionLocalProvider(LocalBringIntoViewSpec.provides(peekOnFocus(side))) {
            LazyRow(Modifier.empty.fillMaxWidth().shelfFocus(spot), state: listState,
                    contentPadding: EdgeInsets(left: side, top: 6, right: side, bottom: 6),
                    horizontalArrangement: .spacedBy(device == .tv ? 8 : 10)) { list in
                if loops {
                    list.items(count: shown.count * loopRounds, contentType: { _ in "card" }) { virtualIndex in
                        let item = shown[virtualIndex % shown.count]
                        ShelfItem(item, kind: kind, size: size, spot: spot, index: virtualIndex % shown.count,
                                  isReturn: virtualIndex == returnCard, changesBackdrop: changesBackdrop, onClick: {
                                      spot.openedId = item.id
                                      onClick(item)
                                  })
                    }
                } else {
                    list.itemsIndexed(shown, key: { _, item in item.id }, contentType: { _, _ in "card" }) { index, item in
                        ShelfItem(item, kind: kind, size: size, spot: spot, index: index, isReturn: index == returnCard,
                                  changesBackdrop: changesBackdrop, onClick: {
                                      spot.openedId = item.id
                                      onClick(item)
                                  })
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
private func ShelfItem(_ item: ShelfCard, kind: ShelfKind, size: CardSize, spot: ShelfSpot, index: Int, isReturn: Bool,
                       changesBackdrop: Bool, onClick: @escaping () -> Void) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    let focused = source.collectIsFocusedAsState().value
    let television = LocalDeviceKind.current == .tv
    let ink = rememberOnBackgroundColor()
    // On TV a focused poster widens to 16:9 at the row's height, its title on glass, as a small spotlight.
    let widens = television && kind == .poster
    let expanded = widens && focused
    let width = expanded ? size.height * 16 / 9 : size.width
    let picture = kind == .wide || expanded ? item.widePicture : item.posterUrl
    if changesBackdrop {
        FollowsInBackdrop(id: item.id, imageUrl: item.posterUrl ?? item.widePicture, source: source)
    }
    Column(Modifier.empty.width(CGFloat(width)), spacing: 6) {
        CardSurface(source: source,
                    modifier: Modifier.empty.size(CGFloat(width), CGFloat(size.height))
                        .cardFocus(spot, id: item.id, index: index, requester: isReturn ? spot.requester : spare),
                    shape: posterShape, label: item.title, onClick: onClick, available: item.available) {
            RemoteImage(picture, contentDescription: item.title, modifier: Modifier.empty.fillMaxSize())
            if expanded {
                FocusedTitle(item.title, maxWidth: CGFloat(width) * 0.7)
            } else if picture == nil && television {
                // No picture and no caption: the title stands in.
                BasicText(item.title, modifier: Modifier.empty.padding(6),
                          style: LocalAppTypography.current.bodySmall.copy(color: Color(1, 1, 1)), overflow: .ellipsis, maxLines: 3)
            }
            if let progress = item.shownProgress { ProgressStrip(progress) }
            if item.watched { WatchedMark() }
        }
        if !television || kind == .wide {
            Caption(item.title, item.subtitle, ink: ink)
        }
    }
}

/// The title on a dark panel in the corner of a focused card. Fill the picture with it.
@Composable
private func FocusedTitle(_ title: String, maxWidth: CGFloat) {
    let colors = LocalGlassColors.current
    Box(Modifier.empty.fillMaxSize().padding(6), contentAlignment: .bottomStart) {
        BasicText(title, modifier: Modifier.empty.widthIn(max: maxWidth).clip(.rounded(4)).background(colors.shade(0.6)).padding(6),
                  style: LocalAppTypography.current.titleSmall.copy(color: colors.onGlass), overflow: .ellipsis, maxLines: 1)
    }
}
