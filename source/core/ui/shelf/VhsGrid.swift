import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// A wall of VHS tapes, spine out: every item the same size, row after row, A–Z as given.

/// `items` as VHS spines on shelves, filling the width (as many to a row as fit). OK or a tap on a
/// spine calls `onClick` with it; focusing it recolours the background like other cards. `state`
/// scrolls it (the letter rail jumps with it). `contentPadding` nil: the screen's side at the
/// start, 16 above and 48 below.
@Composable
public func VhsGrid(
    _ items: [ShelfCard],
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    contentPadding: EdgeInsets? = nil,
    state: LazyGridState? = nil,
    jumpIndex: Int? = nil,
    jumpNumber: Int = 0,
) {
    let side = screenSidePadding()
    let window = LocalWindowInfo.current.containerSize
    let spineWidth = CGFloat(
        vhsSpineWidth(
            device: LocalDeviceKind.current,
            windowWidth: Double(window.width),
            windowHeight: Double(window.height),
        )
    )
    // The gaps between tapes go with their width.
    let scale = spineWidth / CGFloat(vhsCouchSpineWidth)
    let padding =
        contentPadding ?? EdgeInsets(left: side, top: 16, right: CGFloat(vhsRailGap), bottom: 48)
    let ownState = rememberLazyGridState()
    let gridState = state ?? ownState
    let shown = remember(items) { items.oncePerTitle() }
    let spot = rememberShelfSpot()
    // The tape to go back to, read once as the wall comes on screen; after that, the one type-ahead
    // named.
    let returnId = remember { mutableStateOf(spot.openedId) }
    // The last type-ahead jump made, so coming back doesn't make it again.
    let jumped = rememberSaveable { mutableStateOf(jumpNumber) }
    LaunchedEffect(jumpNumber) { _ in
        guard jumpNumber != jumped.value, let jumpIndex, jumpIndex < shown.count else { return }
        jumped.value = jumpNumber
        returnId.value = shown[jumpIndex].id
        await gridState.showItem(jumpIndex)
        if await spot.requester.requestWhenReady() { _ = spot.requester.requestFocus() }
    }
    LaunchedEffect(runOnce) { _ in
        guard let index = shown.firstIndex(where: { $0.id == returnId.value }) else { return }
        await gridState.showItem(index)
        if await spot.requester.requestWhenReady() {
            _ = spot.requester.requestFocus()  // past focusRestorer, see rememberReturnCard
            spot.openedId = nil
        }
    }
    // Most of its tapes rental cases, so the wall is a light one.
    let light = remember(items) {
        items.lazy.filter { $0.spine.color == nil }.count * 2 > items.count
    }
    let filler = remember { TapeFiller() }
    LaunchedEffect(ObjectIdentifier(gridState)) { _ in keepTapesReady(gridState) }
    if wallUsesStubs {
        TapeFillLoop(
            filler,
            state: gridState,
            pitch: spineWidth * CGFloat(vhsSpineAspect) + CGFloat(vhsShelfGap) * scale,
        )
    }
    // No restorer: after a letter jump, moving back in goes to what's showing, not the last tape.
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(pageBringIntoView())) {
        WallPlaceholder(width: spineWidth, light: light) {
            RestsHoverWhileScrolling(gridState, scrolling: { gridState.isScrollInProgress }) {
                LazyVerticalGrid(
                    columns: .adaptive(minSize: spineWidth),
                    modifier.shelfFocus(spot, restores: false),
                    state: gridState,
                    contentPadding: padding,
                    verticalArrangement: .spacedBy(CGFloat(vhsShelfGap) * scale),
                    horizontalArrangement: .spacedBy(CGFloat(vhsSpineGap) * scale),
                ) { grid in
                    grid.itemsIndexed(
                        shown,
                        key: { _, item in item.id },
                        contentType: { _, _ in "spine" },
                    ) { index, item in
                        VhsCard(
                            item,
                            width: spineWidth,
                            spot: spot,
                            filler: filler,
                            index: index,
                            isReturn: item.id == returnId.value,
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

/// One tape: its spine (title art, poster window, badges), focusable like a card. Focused or under
/// the pointer it grows a little and gets a white edge. Where walls use stubs, it is one until
/// `filler` says otherwise, and whole from then on.
@Composable
private func VhsCard(
    _ item: ShelfCard,
    width: CGFloat,
    spot: ShelfSpot,
    filler: TapeFiller,
    index: Int,
    isReturn: Bool,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    let lit = isLit(source)
    let lift = animateFloatState(lit ? 1.05 : 1)
    let spineShape = Shape.rounded(width / 10)
    let filled = remember { mutableStateOf(!wallUsesStubs) }
    if wallUsesStubs && !filled.value {
        DisposableEffect(index) {
            filler.wait(index, fill: { filled.value = true }, empty: { filled.value = false })
            return { filler.leave(index) }
        }
    }
    if filled.value || lit {
        FollowsInBackdrop(id: item.id, imageUrl: item.wideUrl, source: source)
    }
    Box(
        Modifier.empty
            .cardFocus(
                spot,
                id: item.id,
                index: index,
                requester: isReturn ? spot.requester : spare,
            )
            .graphicsLayer {
                $0.scaleX = CGFloat(lift.value)
                $0.scaleY = CGFloat(lift.value)
            }
            .clip(spineShape)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                onClickLabel: item.title,
                role: .button,
                onClick: onClick,
            )
            .border(lit ? 3 : 1, Color(1, 1, 1, lit ? 1 : 0), shape: spineShape)
    ) {
        if filled.value {
            VhsSpine(item.title, look: item.spine, width: width)
        } else {
            VhsStub(item.title, look: item.spine, width: width)
        }
    }
}
