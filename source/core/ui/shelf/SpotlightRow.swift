import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let spotlightShape = Shape.rounded(8)
private let spotlightPanelShape = Shape.rounded(4)

/// A big looping row of backdrop cards, the focused one in the middle: each with its title, facts
/// and overview on a glass panel.
///
/// `initialFocus`: set while the starting (centre) card should take focus when it appears; it then
/// calls `onInitialFocus`. Pass nil once that's happened (e.g. coming back to the screen). Made to
/// span the window's width: the cards centre on it.
@Composable
public func SpotlightRow(
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    initialFocus: FocusRequester? = nil,
    onInitialFocus: @escaping () -> Void = {},
) {
    if !items.isEmpty {
        SpotlightCards(
            items,
            onClick: onClick,
            modifier: modifier,
            initialFocus: initialFocus,
            onInitialFocus: onInitialFocus,
        )
    }
}

@Composable
private func SpotlightCards(
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    initialFocus: FocusRequester?,
    onInitialFocus: @escaping () -> Void,
) {
    let windowWidth = LocalWindowInfo.current.containerSize.width
    let size = spotlightSize()
    let loops = items.count > 1
    let initialIndex = loops ? items.count * (loopRounds / 2) : 0
    let spot = rememberShelfSpot()
    let ids = remember(items) { items.map(\.id) }
    // A new length moves every card's index: start again, on the card focus was on.
    let listState = rememberSpotlightState(
        items.count,
        initialIndex + max(ids.firstIndex(of: spot.focusedId ?? "") ?? 0, 0),
    )
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: loops)
    // Padding: the starting card begins centred.
    let side = max((windowWidth - CGFloat(size.width)) / 2, 0)
    // With a finger or a pointer no card has the focus: the background follows the card the row
    // rests on. A TV's follows the focus.
    if LocalDeviceKind.current != .tv { CentredCardInBackdrop(listState, items) }
    let look = SpotlightLook(
        size: size,
        spot: spot,
        returnCard: returnCard,
        initialIndex: initialIndex,
        initialFocus: initialFocus,
        onInitialFocus: onInitialFocus,
    )
    // Each card focus moves to scrolls to the centre. Only this row.
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(centerOnFocus)) {
        RestsHoverWhileScrolling(listState, scrolling: { listState.isScrollInProgress }) {
            LazyRow(
                modifier.fillMaxWidth().height(CGFloat(size.height) + 8).shelfFocus(spot),
                state: listState,
                contentPadding: EdgeInsets(left: side, top: 4, right: side, bottom: 4),
                horizontalArrangement: .spacedBy(spotlightGap()),
                // A swipe ends with a card in the centre.
                flingBehavior: rememberRowSnap(listState, centre: true, firm: true),
            ) { list in
                spotlightItems(list, items, look: look, loops: loops, onClick: onClick)
            }
        }
    }
}

@Composable
private func spotlightSize() -> CardSize {
    spotlightCardSize(
        device: LocalDeviceKind.current,
        window: LocalWindowClass.current,
        windowWidth: Double(LocalWindowInfo.current.containerSize.width),
    )
}

/// Closer on a phone, where the card is as wide as the content: more of its neighbours shows.
@Composable
private func spotlightGap() -> CGFloat {
    LocalDeviceKind.current == .tv ? 16 : LocalLayoutStyle.current == .phone ? 8 : 12
}

/// What every card of the row shares.
private struct SpotlightLook {
    let size: CardSize
    let spot: ShelfSpot
    let returnCard: Int?
    let initialIndex: Int
    let initialFocus: FocusRequester?
    let onInitialFocus: () -> Void
}

private func spotlightItems(
    _ list: LazyListScope,
    _ items: [ShelfCard],
    look: SpotlightLook,
    loops: Bool,
    onClick: @escaping (ShelfCard) -> Void,
) {
    list.items(count: items.count * (loops ? loopRounds : 1), contentType: { _ in "spotlight" }) {
        virtualIndex in
        let item = items[virtualIndex % items.count]
        // Only the starting (centre) card gets the requester; it's the one focused on load.
        SpotlightCard(
            item,
            size: look.size,
            spot: look.spot,
            index: virtualIndex % items.count,
            isReturn: virtualIndex == look.returnCard,
            initialFocus: virtualIndex == look.initialIndex ? look.initialFocus : nil,
            onInitialFocus: look.onInitialFocus,
            onClick: {
                look.spot.openedId = item.id
                onClick(item)
            },
        )
    }
}

/// The background takes the colours of the card in the row's middle, each time the row comes to
/// rest.
@Composable
private func CentredCardInBackdrop(_ listState: LazyListState, _ items: [ShelfCard]) {
    let backdrop = LocalBackdrop.current
    let resting = remember(ObjectIdentifier(listState)) {
        computedStateOf { restingCentre(listState) }
    }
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
    return centredIndex(
        info.visibleItemsInfo.map {
            RowSlot(index: $0.index, offset: Int($0.offset), size: Int($0.size))
        },
        start: Int(info.viewportStartOffset),
        end: Int(info.viewportEndOffset),
    )
}

/// The spotlight's list state, made again when the number of cards changes.
@Composable
private func rememberSpotlightState(_ count: Int, _ startIndex: Int) -> LazyListState {
    remember(count) { LazyListState(firstVisibleItemIndex: startIndex) }
}

/// One spotlight card: the backdrop, and its title, badges, facts and overview on a glass panel. It
/// grows no bigger when focused; the white edge shows it.
@Composable
private func SpotlightCard(
    _ item: ShelfCard,
    size: CardSize,
    spot: ShelfSpot,
    index: Int,
    isReturn: Bool,
    initialFocus: FocusRequester?,
    onInitialFocus: @escaping () -> Void,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    // The card's own glass source: the title panel blurs this card's picture, not the screen's
    // background behind the whole row.
    let cardHaze = remember { HazeState() }
    // Where glass can't blur live (Android 12 and older, Linux) it blurs a copy of a picture: give
    // it this card's own (small: it is only blurred) and where it is drawn, or the panel would show
    // the screen's background.
    let cardFrame = rememberGlassFrame()
    let cardPicture = rememberRemoteBitmap(
        liveGlassSupported ? nil : item.backdropUrl ?? item.wideUrl,
        width: 480,
        height: 270,
        forGlass: true,
    )
    let picture = item.backdropUrl ?? item.wideUrl
    if let initialFocus { TakesFirstFocus(initialFocus, then: onInitialFocus) }
    FollowsInBackdrop(id: item.id, imageUrl: item.widePicture, source: source)
    CardSurface(
        source: source,
        modifier: Modifier.empty.focusRequester(initialFocus ?? spare)
            .size(CGFloat(size.width), CGFloat(size.height))
            .cardFocus(
                spot,
                id: item.id,
                index: index,
                requester: isReturn ? spot.requester : FocusRequester.Default,
            ),
        shape: spotlightShape,
        label: item.title,
        onClick: onClick,
        liftedScale: 1,
    ) {
        RemoteImage(
            picture,
            contentDescription: item.title,
            modifier: Modifier.empty.fillMaxSize().glassSource(cardHaze).cardGlassFrame(cardFrame),
        )
        ProvideGlassBackground(cardPicture, frame: cardFrame) {
            SpotlightPanel(item, cardHaze: cardHaze)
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
                BasicText(
                    facts,
                    style: LocalAppTypography.current.labelMedium.copy(color: color),
                    overflow: .ellipsis,
                    maxLines: 1,
                )
            }
        }
    }
}

/// Given a requester, a card takes focus once it's on screen.
@Composable
private func TakesFirstFocus(_ requester: FocusRequester, then done: @escaping () -> Void) {
    LaunchedEffect(ObjectIdentifier(requester)) { _ in
        if await requester.requestWhenReady() { done() }
    }
}

/// The title, badges, facts and overview on a glass panel along the card's bottom.
@Composable
private func SpotlightPanel(_ item: ShelfCard, cardHaze: HazeState) {
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let compact = LocalLayoutStyle.current == .phone
    let ink = colors.onGlass
    Box(Modifier.empty.fillMaxSize().padding(8), contentAlignment: .bottomStart) {
        // A darker shade of the picture's colour, not the default lightening tint: white text stays
        // readable over a bright patch.
        HourGlassCard(
            hazeState: cardHaze,
            modifier: Modifier.empty.fillMaxWidth(compact ? 0.92 : 0.7),
            spacing: 4,
            contentPadding: compact ? 10 : 16,
            shape: spotlightPanelShape,
            tint: colors.shade(0.4),
        ) {
            BasicText(
                item.title,
                style: (compact ? typography.headlineSmall : typography.displaySmall)
                    .copy(color: ink),
                overflow: .ellipsis,
                maxLines: 1,
            )
            CardFactsRow(item.badges, item.facts, color: ink)
            if let overview = item.overview {
                BasicText(
                    overview,
                    style: typography.bodyMedium.copy(color: ink),
                    overflow: .ellipsis,
                    maxLines: compact ? 2 : 3,
                )
            }
        }
    }
}
