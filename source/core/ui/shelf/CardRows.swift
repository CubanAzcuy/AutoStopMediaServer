import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Shelf rows for things that aren't titles: people (round faces) and stills (16:9 pictures, for
// chapters, extras, episodes). Each card is a picture with a caption under it. Titles use
// PosterShelf (MediaRows.swift). All rows line up: same title, same side gap.

/// Space between cards in a row.
private let cardGap: CGFloat = 14

/// Space between faces in the cast & crew row: closer, so more of the cast fits on screen.
private let peopleGap: CGFloat = 4

/// A titled row of round faces with names and roles: cast and crew.
@Composable
public func PeopleRow(
    _ title: String,
    _ people: [PersonCardItem],
    onClick: @escaping (PersonCardItem) -> Void,
    modifier: Modifier = .empty,
) {
    let side = CGFloat(personCardSize(device: LocalDeviceKind.current))
    // A face doesn't open another screen, so there's nothing to come back to.
    CaptionedRow(title, people, modifier: modifier, spacing: peopleGap, opensScreen: false) {
        person,
        ink,
        spot,
        index,
        isReturn,
        _ in
        CaptionedCard(
            id: person.id,
            person.name,
            person.role,
            person.imageUrl,
            ink: ink,
            width: side,
            height: side,
            shape: .circle,
            spot: spot,
            index: index,
            isReturn: isReturn,
            onClick: { onClick(person) },
        )
    }
}

/// A titled row of 16:9 pictures with captions: chapters, extras, episodes.
@Composable
public func StillRow(
    _ title: String,
    _ stills: [StillCardItem],
    onClick: @escaping (StillCardItem) -> Void,
    modifier: Modifier = .empty,
) {
    let size = wideCardSize(device: LocalDeviceKind.current, window: LocalWindowClass.current)
    CaptionedRow(title, stills, modifier: modifier, spacing: cardGap, opensScreen: true) {
        still,
        ink,
        spot,
        index,
        isReturn,
        opened in
        CaptionedCard(
            id: still.id,
            still.title,
            still.subtitle,
            still.imageUrl,
            ink: ink,
            width: CGFloat(size.width),
            height: CGFloat(size.height),
            shape: posterShape,
            spot: spot,
            index: index,
            isReturn: isReturn,
            onClick: {
                opened()
                onClick(still)
            },
        )
    }
}

/// A shelf's title, lined up with its first card. `sideGap` nil: the screen's side padding.
@Composable
public func ShelfTitle(_ title: String, sideGap: CGFloat? = nil, modifier: Modifier = .empty) {
    let side = sideGap ?? screenSidePadding()
    OnBackgroundText(
        title,
        ink: rememberOnBackgroundColor(),
        style: LocalAppTypography.current.titleLarge,
        modifier: modifier.padding(horizontal: side, vertical: 8),
        maxLines: 1,
    )
}

/// The rows' frame: a title, then `items` in a row; the focused card stops near the leading edge.
/// `card` calls `opened` on an OK that leaves the screen (`opensScreen`).
@Composable
private func CaptionedRow<Item: Identifiable & Hashable>(
    _ title: String,
    _ items: [Item],
    modifier: Modifier = .empty,
    spacing: CGFloat,
    opensScreen: Bool,
    card:
        @escaping (
            _ item: Item, _ ink: MutableState<Color>, _ spot: ShelfSpot, _ index: Int,
            _ isReturn: Bool,
            _ opened: @escaping () -> Void
        ) -> Void,
) where Item.ID == String {
    let side = screenSidePadding()
    // Once for the row, not in every card.
    let ink = rememberOnBackgroundColor()
    let spot = rememberShelfSpot()
    let listState = rememberLazyListState()
    let shown = remember(items) { items.oncePerTitle() }
    let ids = remember(items) { shown.map(\.id) }
    let returnCard = rememberReturnCard(listState, spot, ids: ids, loops: false)
    if !shown.isEmpty {
        Column(modifier.fillMaxWidth()) {
            ShelfTitle(title, sideGap: side)
            CompositionLocalProvider(LocalBringIntoViewSpec.provides(peekOnFocus(side))) {
                // Vertical room for the focused card's border and growth.
                RestsHoverWhileScrolling(listState, scrolling: { listState.isScrollInProgress }) {
                    LazyRow(
                        Modifier.empty.fillMaxWidth().shelfFocus(spot),
                        state: listState,
                        contentPadding: EdgeInsets(left: side, top: 8, right: side, bottom: 8),
                        horizontalArrangement: .spacedBy(spacing),
                        // A swipe ends with a card's leading edge under the title.
                        flingBehavior: rememberRowSnap(listState),
                    ) { list in
                        // One kind of card per row, so one content type: cards are reused as it
                        // scrolls.
                        list.itemsIndexed(
                            shown,
                            key: { _, item in item.id },
                            contentType: { _, _ in "card" },
                        ) { index, item in
                            card(item, ink, spot, index, index == returnCard) {
                                if opensScreen { spot.openedId = item.id }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// A picture in `shape`, focusable (grows a little, white edge), with a title and subtitle under
/// it.
@Composable
private func CaptionedCard(
    id: String,
    _ title: String,
    _ subtitle: String?,
    _ imageUrl: String?,
    ink: MutableState<Color>,
    width: CGFloat,
    height: CGFloat,
    shape: Shape,
    spot: ShelfSpot,
    index: Int,
    isReturn: Bool,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    Column(Modifier.empty.width(width), spacing: 6) {
        CardSurface(
            source: source,
            modifier: Modifier.empty.size(width, height)
                .cardFocus(
                    spot,
                    id: id,
                    index: index,
                    requester: isReturn ? spot.requester : spare,
                ),
            shape: shape,
            label: title,
            onClick: onClick,
            liftedScale: 1.06,
        ) {
            RemoteImage(
                imageUrl,
                contentDescription: title,
                modifier: Modifier.empty.fillMaxSize(),
            )
        }
        Caption(title, subtitle, ink: ink)
    }
}
