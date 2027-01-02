import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// How faint the show's poster is behind an episode's still.
private let showPosterAlpha: CGFloat = 0.35

/// Cards across the window, every one the same size (2:3, the width shared out) with its title
/// under it, in the order given and never moving: one that can't play now is faded, not taken out.
/// A movie is its poster; an episode (`stillUrl`), its own still across the middle of its show's
/// faded poster. The length sits in the corner.
///
/// `contentPadding` nil: the screen's sides, 24 above and 48 below; pass more to leave room for a
/// `TabBar` or a `GlassTabBar`. `focusFirst` nil: the first card takes focus when the grid appears
/// on TV only (off where something else has it, like a search field). Back from a card's screen,
/// focus is on that card again, or on the one now in its place when it has gone. `header`: a
/// full-width line above the cards. `state`: to scroll it, as a `LetterRail` does.
@Composable
public func PosterGrid(
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    contentPadding: EdgeInsets? = nil,
    focusFirst: Bool? = nil,
    state: LazyGridState? = nil,
    changesBackdrop: Bool = true,
    header: (() -> Void)? = nil,
) {
    let (columns, gap) = posterColumns()
    let side = screenSidePadding()
    let padding = contentPadding ?? EdgeInsets(left: side, top: 24, right: side, bottom: 48)
    let spot = rememberShelfSpot()
    let ownState = rememberLazyGridState()
    let gridState = state ?? ownState
    TopBarFollowsGrid(gridState)
    let shown = remember(items) { items.oncePerTitle() }
    let ids = remember(items) { shown.map(\.id) }
    let returnId = rememberReturnTile(
        gridState,
        spot,
        ids: ids,
        focusFirst: focusFirst ?? (LocalDeviceKind.current == .tv),
        headers: header == nil ? 0 : 1,
    )
    // The ink once for the grid, not in every card.
    let look = GridLook(
        ink: rememberOnBackgroundColor(),
        spot: spot,
        changesBackdrop: changesBackdrop,
    )
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(pageBringIntoView())) {
        RestsHoverWhileScrolling(gridState, scrolling: { gridState.isScrollInProgress }) {
            LazyVerticalGrid(
                columns: .fixed(columns),
                modifier.fillMaxSize().shelfFocus(spot),
                state: gridState,
                contentPadding: padding,
                verticalArrangement: .spacedBy(gap),
                horizontalArrangement: .spacedBy(gap),
            ) { grid in
                if let header { headerItem(grid, header) }
                posterItems(grid, shown, look: look, returnId: returnId, onClick: onClick)
            }
        }
    }
}

/// What every card of one grid shares.
private struct GridLook {
    let ink: ReadState<Color>
    let spot: ShelfSpot
    let changesBackdrop: Bool
}

private func posterItems(
    _ grid: LazyGridScope,
    _ shown: [ShelfCard],
    look: GridLook,
    returnId: String?,
    onClick: @escaping (ShelfCard) -> Void,
) {
    grid.itemsIndexed(shown, key: { _, item in item.id }, contentType: { _, _ in "tile" }) {
        index,
        item in
        PosterCard(
            item,
            ink: look.ink,
            spot: look.spot,
            index: index,
            isReturn: item.id == returnId,
            changesBackdrop: look.changesBackdrop,
            onClick: {
                look.spot.openedId = item.id
                onClick(item)
            },
        )
    }
}

/// How many cards across, and the gap between them.
@Composable
private func posterColumns() -> (Int, CGFloat) {
    let device = LocalDeviceKind.current
    let window = LocalWindowClass.current
    let width = Double(LocalWindowInfo.current.containerSize.width)
    return (
        posterGridColumns(device: device, window: window, windowWidth: width),
        CGFloat(posterGridGap(device: device, window: window)),
    )
}

/// A full-width line above the cards.
private func headerItem(_ grid: LazyGridScope, _ header: @escaping () -> Void) {
    grid.item(
        key: "header",
        span: { scope in GridItemSpan(scope.maxLineSpan) },
        contentType: "header",
    ) { header() }
}

/// Moves focus to a card when the grid should: as it first appears (`focusFirst`), back from a
/// card's screen, and when the card that had focus is gone. Returns that card's id, for
/// `cardFocus`. `headers`: grid items before the first card.
@Composable
private func rememberReturnTile(
    _ gridState: LazyGridState,
    _ spot: ShelfSpot,
    ids: [String],
    focusFirst: Bool,
    headers: Int,
) -> String? {
    let returnId = remember { mutableStateOf(nil as String?) }
    let appeared = remember { mutableStateOf(false) }
    // Read while composing: the old cards are still there, so this is where focus really is.
    let lost = remember(ids) {
        spot.hasFocus && spot.focusedId != nil && !ids.contains(spot.focusedId ?? "")
    }
    LaunchedEffect(ids) { _ in
        if ids.isEmpty { return }
        let returning = spot.openedId != nil
        if !returning && !lost && (appeared.value || !focusFirst) { return }
        let wanted = spot.openedId ?? spot.focusedId
        let index =
            ids.firstIndex(of: wanted ?? "") ?? min(max(spot.focusedIndex, 0), ids.count - 1)
        returnId.value = ids[index]
        await gridState.showItem(index + headers)
        if await spot.requester.requestWhenReady() {
            _ = spot.requester.requestFocus()  // past focusRestorer, see rememberReturnCard
            spot.openedId = nil
            appeared.value = true
        }
    }
    return returnId.value
}

/// The picture (focusable), then the title under it; all faded when it can't play now.
@Composable
private func PosterCard(
    _ item: ShelfCard,
    ink: ReadState<Color>,
    spot: ShelfSpot,
    index: Int,
    isReturn: Bool,
    changesBackdrop: Bool,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    let compact = LocalLayoutStyle.current == .phone
    if changesBackdrop {
        FollowsInBackdrop(id: item.id, imageUrl: item.posterUrl, source: source)
    }
    Column(Modifier.empty.fillMaxWidth(), spacing: compact ? 4 : 8) {
        CardSurface(
            source: source,
            shape: gridPosterShape,
            label: item.title,
            onClick: onClick,
            modifier: Modifier.empty.fillMaxWidth().aspectRatio(2.0 / 3.0)
                .cardFocus(
                    spot,
                    id: item.id,
                    index: index,
                    requester: isReturn ? spot.requester : spare,
                ),
            liftedScale: 1.06,
            available: item.available,
        ) {
            CardPicture(item)
            if let length = item.length { LengthBadge(length) }
            if let progress = item.shownProgress { ProgressStrip(progress) }
            if item.watched { WatchedMark() }
        }
        PosterCaption(item, ink: ink)
    }
}

/// The title under a card, and the line under it.
@Composable
private func PosterCaption(_ item: ShelfCard, ink: ReadState<Color>) {
    let typography = LocalAppTypography.current
    let captionAlpha: Float = item.available ? 1 : 0.3
    OnBackgroundText(
        item.title,
        ink: ink,
        style: typography.bodyMedium,
        alpha: captionAlpha,
        maxLines: 2,
    )
    if let subtitle = item.subtitle {
        OnBackgroundText(
            subtitle,
            ink: ink,
            style: typography.bodySmall,
            alpha: captionAlpha * 0.75,
            maxLines: 1,
        )
    }
}

/// A movie's poster; an episode's still on its show's faded poster.
@Composable
private func CardPicture(_ item: ShelfCard) {
    if let still = item.stillUrl {
        // Black behind it all, which frames the faded poster.
        Box(Modifier.empty.fillMaxSize().background(Color(0, 0, 0))) {}
        RemoteImage(
            item.posterUrl,
            contentDescription: nil,
            modifier: Modifier.empty.fillMaxSize().alpha(showPosterAlpha),
            fill: nil,
        )
        Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
            RemoteImage(
                still,
                contentDescription: item.title,
                modifier: Modifier.empty.fillMaxWidth().aspectRatio(16.0 / 9.0),
            )
        }
    } else {
        RemoteImage(
            item.posterUrl,
            contentDescription: item.title,
            modifier: Modifier.empty.fillMaxSize().background(Color(0, 0, 0)),
        )
    }
}

/// "22 min", on a dark pill, readable on any picture. Fill the picture with it.
@Composable
private func LengthBadge(_ text: String) {
    Box(
        Modifier.empty.fillMaxSize().padding(start: 8, end: 8, bottom: 14),
        contentAlignment: .bottomEnd,
    ) {
        BasicText(
            text,
            modifier: Modifier.empty.clip(.rounded(6)).background(Color(0, 0, 0, 0.7))
                .padding(horizontal: 6, vertical: 2),
            style: LocalAppTypography.current.labelMedium.copy(color: Color(1, 1, 1)),
            maxLines: 1,
        )
    }
}
