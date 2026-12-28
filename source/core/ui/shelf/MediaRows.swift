import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let spotlightShape = Shape.rounded(8)
private let spotlightPanelShape = Shape.rounded(4)
private let focusedPanelShape = Shape.rounded(4)

/// A shelf of fewer titles than this wraps onto lines; this many or more make a row.
private let wrapBelow = 14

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
    let gap: CGFloat = LocalDeviceKind.current == .tv ? 16 : LocalLayoutStyle.current == .phone ? 8 : 12
    let ids = remember(items) { items.map(\.id) }
    // A new length moves every card's index: start again, on the card focus was on.
    let listState = rememberSpotlightState(items.count, initialIndex + max(ids.firstIndex(of: spot.focusedId ?? "") ?? 0, 0))
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: loops)
    // Padding: the starting card begins centred.
    let side = max((windowWidth - CGFloat(size.width)) / 2, 0)
    // With a finger or a pointer no card has the focus: the background follows the card the row rests on. A TV's follows the focus.
    if LocalDeviceKind.current != .tv { CentredCardInBackdrop(listState, items) }
    // Each card focus moves to scrolls to the centre. Only this row.
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(centerOnFocus)) {
        LazyRow(modifier.fillMaxWidth().height(CGFloat(size.height) + 8).shelfFocus(spot), state: listState,
                contentPadding: EdgeInsets(left: side, top: 4, right: side, bottom: 4),
                // Closer on a phone, where the card is as wide as the content: more of its neighbours shows.
                horizontalArrangement: .spacedBy(gap),
                // A swipe ends with a card in the centre.
                flingBehavior: rememberRowSnap(listState, centre: true, firm: true)) { list in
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

/// The background takes the colours of the card in the row's middle, each time the row comes to rest.
@Composable
private func CentredCardInBackdrop(_ listState: LazyListState, _ items: [ShelfCard]) {
    let backdrop = LocalBackdrop.current
    let resting = remember(ObjectIdentifier(listState)) { computedStateOf { restingCentre(listState) } }
    let index = resting.value
    LaunchedEffect(index, items.count) { _ in
        guard let index, !items.isEmpty else { return }
        let item = items[index % items.count]
        backdrop?.focus(id: item.id, imageUrl: item.widePicture)
    }
}

/// The card in the row's middle; nil while the row moves.
private func restingCentre(_ listState: LazyListState) -> Int? {
    if listState.isScrollInProgress { return nil }
    let info = listState.layoutInfo
    return centredIndex(info.visibleItemsInfo.map { RowSlot(index: $0.index, offset: Int($0.offset), size: Int($0.size)) },
                        start: Int(info.viewportStartOffset), end: Int(info.viewportEndOffset))
}

/// The spotlight's list state, made again when the number of cards changes.
@Composable
private func rememberSpotlightState(_ count: Int, _ startIndex: Int) -> LazyListState {
    remember(count) { LazyListState(firstVisibleItemIndex: startIndex) }
}

/// One spotlight card: the backdrop, and its title, badges, facts and overview on a glass panel. It grows no bigger when focused; the white edge
/// shows it.
@Composable
private func SpotlightCard(_ item: ShelfCard, size: CardSize, spot: ShelfSpot, index: Int, isReturn: Bool, initialFocus: FocusRequester?,
                           onInitialFocus: @escaping () -> Void, onClick: @escaping () -> Void) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    // The card's own glass source: the title panel blurs this card's picture, not the screen's background behind the whole row.
    let cardHaze = remember { HazeState() }
    // Where glass can't blur live (Android 12 and older, Linux) it blurs a copy of a picture: give it this card's own (small: it is only
    // blurred) and where it is drawn, or the panel would show the screen's background.
    let cardFrame = rememberGlassFrame()
    let cardPicture = rememberRemoteBitmap(liveGlassSupported ? nil : item.backdropUrl ?? item.wideUrl, width: 480, height: 270, forGlass: true)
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
        RemoteImage(picture, contentDescription: item.title,
                    modifier: Modifier.empty.fillMaxSize().glassSource(cardHaze).cardGlassFrame(cardFrame))
        ProvideGlassBackground(cardPicture, frame: cardFrame) {
            let ink = LocalGlassColors.current.onGlass
            Box(Modifier.empty.fillMaxSize().padding(8), contentAlignment: .bottomStart) {
                // A darker shade of the picture's colour, not the default lightening tint: white text stays readable over a bright patch.
                HourGlassCard(hazeState: cardHaze, modifier: Modifier.empty.fillMaxWidth(compact ? 0.92 : 0.7), spacing: 4,
                              contentPadding: compact ? 10 : 16, shape: spotlightPanelShape, tint: colors.shade(0.4)) {
                    BasicText(item.title, style: (compact ? typography.headlineSmall : typography.displaySmall).copy(color: ink),
                              overflow: .ellipsis, maxLines: 1)
                    CardFactsRow(item.badges, item.facts, color: ink)
                    if let overview = item.overview {
                        BasicText(overview, style: typography.bodyMedium.copy(color: ink), overflow: .ellipsis, maxLines: compact ? 2 : 3)
                    }
                }
            }
        }
        if let progress = item.shownProgress { ProgressStrip(progress) }
    }
}

/// The badges, then the facts they don't say, on one line.
@Composable
private func CardFactsRow(_ badges: [MediaBadge], _ facts: String?, color: Color) {
    if !badges.isEmpty || facts != nil {
        Row(horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
            MediaBadgeRow(badges, height: 18)
            if let facts {
                BasicText(facts, style: LocalAppTypography.current.labelMedium.copy(color: color), overflow: .ellipsis, maxLines: 1)
            }
        }
    }
}

/// A titled row of poster cards that runs off the side of the screen. In the TV style the focused card widens to its wide picture with its
/// title on glass and its badges in the corner; on TV the row also loops round from `shelfLoopFrom` items. Elsewhere than on TV each card
/// has its title under it. Nothing for no `items`.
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

/// A shelf of titles sized to how many there are: fewer than `wrapBelow` wrap onto as many lines as they need (`WrappedShelf`); more are
/// one row (`PosterShelf`, which on TV repeats its cards round and round: right for a full shelf, odd for three).
@Composable
public func MediaShelf(_ title: String, _ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier = .empty,
                       changesBackdrop: Bool = true) {
    if items.count < wrapBelow {
        WrappedShelf(title, items, onClick: onClick, modifier: modifier, changesBackdrop: changesBackdrop)
    } else {
        PosterShelf(title, items, onClick: onClick, modifier: modifier, changesBackdrop: changesBackdrop)
    }
}

/// A titled shelf whose cards wrap onto new lines, each once. For a few titles (see `MediaShelf`).
@Composable
public func WrappedShelf(_ title: String, _ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier = .empty,
                         changesBackdrop: Bool = true) {
    if !items.isEmpty {
        WrappedCards(title, items, onClick: onClick, modifier: modifier, changesBackdrop: changesBackdrop)
    }
}

@Composable
private func WrappedCards(_ title: String, _ items: [ShelfCard], onClick: @escaping (ShelfCard) -> Void, modifier: Modifier,
                          changesBackdrop: Bool) {
    let size = posterCardSize(device: LocalDeviceKind.current, window: LocalWindowClass.current)
    let side = screenSidePadding()
    let spot = rememberShelfSpot()
    // Once for the shelf, not in every card.
    let ink = rememberOnBackgroundColor()
    let shown = remember(items) { items.oncePerTitle() }
    // The card to go back to, read once, as the shelf comes on screen.
    let returnId = remember { spot.openedId }
    LaunchedEffect(true) { _ in
        guard shown.contains(where: { $0.id == returnId }) else { return }
        if await spot.requester.requestWhenReady() {
            _ = spot.requester.requestFocus()      // past focusRestorer, see rememberReturnCard
            spot.openedId = nil
        }
    }
    Column(modifier.fillMaxWidth()) {
        ShelfTitle(title, sideGap: side)
        FlowRow(Modifier.empty.fillMaxWidth().padding(horizontal: side).shelfFocus(spot), horizontalArrangement: .spacedBy(8),
                verticalArrangement: .spacedBy(16)) {
            for (index, item) in shown.enumerated() {
                key(item.id) {
                    ShelfItem(item, kind: .poster, size: size, ink: ink, spot: spot, index: index, isReturn: item.id == returnId,
                              changesBackdrop: changesBackdrop, onClick: {
                                  spot.openedId = item.id
                                  onClick(item)
                              })
                }
            }
        }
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
    // Once for the row, not in every card.
    let ink = rememberOnBackgroundColor()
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
                    horizontalArrangement: .spacedBy(device == .tv ? 8 : 10),
                    // A swipe ends with a card's leading edge under the title.
                    flingBehavior: rememberRowSnap(listState)) { list in
                if loops {
                    list.items(count: shown.count * loopRounds, contentType: { _ in "card" }) { virtualIndex in
                        let item = shown[virtualIndex % shown.count]
                        ShelfItem(item, kind: kind, size: size, ink: ink, spot: spot, index: virtualIndex % shown.count,
                                  isReturn: virtualIndex == returnCard, changesBackdrop: changesBackdrop, onClick: {
                                      spot.openedId = item.id
                                      onClick(item)
                                  })
                    }
                } else {
                    list.itemsIndexed(shown, key: { _, item in item.id }, contentType: { _, _ in "card" }) { index, item in
                        ShelfItem(item, kind: kind, size: size, ink: ink, spot: spot, index: index, isReturn: index == returnCard,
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
private func ShelfItem(_ item: ShelfCard, kind: ShelfKind, size: CardSize, ink: MutableState<Color>, spot: ShelfSpot, index: Int, isReturn: Bool,
                       changesBackdrop: Bool, onClick: @escaping () -> Void) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    let lit = isLit(source)
    let television = LocalDeviceKind.current == .tv
    // In the TV style a focused poster widens to 16:9 at the row's height, its title on glass, as a small spotlight.
    let widens = LocalLayoutStyle.current == .tv && kind == .poster
    let expanded = widens && lit
    let width = expanded ? size.height * 16 / 9 : size.width
    let picture = kind == .wide || expanded ? item.widePicture : item.posterUrl
    // Its own glass, like a spotlight card's: it blurs this card's picture.
    let cardHaze = remember { HazeState() }
    let cardFrame = rememberGlassFrame()
    let cardPicture = rememberRemoteBitmap(expanded && !liveGlassSupported ? item.widePicture : nil, width: 320, height: 180, forGlass: true)
    if changesBackdrop {
        FollowsInBackdrop(id: item.id, imageUrl: item.posterUrl ?? item.widePicture, source: source)
    }
    Column(Modifier.empty.width(CGFloat(width)), spacing: 6) {
        CardSurface(source: source,
                    modifier: Modifier.empty.size(CGFloat(width), CGFloat(size.height))
                        .cardFocus(spot, id: item.id, index: index, requester: isReturn ? spot.requester : spare),
                    shape: posterShape, label: item.title, onClick: onClick, available: item.available) {
            RemoteImage(picture, contentDescription: item.title,
                        modifier: Modifier.empty.fillMaxSize().glassSource(cardHaze).cardGlassFrame(cardFrame))
            if let progress = item.shownProgress { ProgressStrip(progress) }
            if item.watched { WatchedMark() }
            if expanded {
                ProvideGlassBackground(cardPicture, frame: cardFrame) {
                    FocusedPanel(item, cardHaze: cardHaze, width: CGFloat(width))
                }
            } else if picture == nil && television {
                // No picture and no caption: the title stands in.
                BasicText(item.title, modifier: Modifier.empty.padding(6),
                          style: LocalAppTypography.current.bodySmall.copy(color: Color(1, 1, 1)), overflow: .ellipsis, maxLines: 3)
            }
        }
        if !television || kind == .wide {
            // The widened card says its title on the picture.
            Caption(item.title, item.subtitle, ink: ink, shown: !expanded)
        }
    }
}

/// What a widened poster shows over its picture: its badges in the top corner, and its title on a glass panel in the display font, as wide
/// as the title up to 70% of the card.
@Composable
private func FocusedPanel(_ item: ShelfCard, cardHaze: HazeState, width: CGFloat) {
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let display = typography.displaySmall.copy(color: colors.onGlass, fontSize: .sp(typography.bodySmall.fontSize.value + 3),
                                               lineHeight: .sp(typography.bodySmall.lineHeight.value + 3))
    // Left of the watched mark, and above the progress strip.
    Box(Modifier.empty.fillMaxSize().padding(top: 6, end: item.watched ? 32 : 6), contentAlignment: .topEnd) {
        MediaBadgeRow(item.badges, height: 14)
    }
    Box(Modifier.empty.fillMaxSize().padding(start: 6, bottom: item.shownProgress == nil ? 6 : 14), contentAlignment: .bottomStart) {
        HourGlassCard(hazeState: cardHaze, modifier: Modifier.empty.widthIn(max: width * 0.7), contentPadding: 6, blurRadius: 8,
                      shape: focusedPanelShape, tint: colors.shade(0.4)) {
            BasicText(item.title, style: display, overflow: .ellipsis, maxLines: 1)
        }
    }
}
