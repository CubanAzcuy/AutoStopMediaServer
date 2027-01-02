import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Where focus was in a shelf or grid. A row gets it back when focus moves into it again
// (focusRestorer), and, after OK on a card opened another screen, when it comes back on screen.

/// `rememberReturnCard`: no card to go back to.
let noCard = -1

private let directionKeys: [Key] = [.DirectionUp, .DirectionDown, .DirectionLeft, .DirectionRight]

/// A shelf's memory, kept with the screen. Not state: nothing redraws for it, it's read as the
/// shelf (or its new list) is composed. `openedId`: the card OK was pressed on, until focus moves
/// on. `focusedId` / `focusedIndex`: the card focus was on last.
final class ShelfSpot {
    var openedId: String?
    var focusedId: String?
    var focusedIndex: Int
    var hasFocus = false
    /// On the card to go back to.
    let requester = FocusRequester()

    init(openedId: String? = nil, focusedId: String? = nil, focusedIndex: Int = 0) {
        self.openedId = openedId
        self.focusedId = focusedId
        self.focusedIndex = focusedIndex
    }

    func focused(_ id: String, index: Int) {
        if id != openedId { openedId = nil }
        focusedId = id
        focusedIndex = index
    }

    /// An empty string stands for nil: a saved list holds no nils.
    static let saver: Saver<ShelfSpot, [Any]> = listSaver(
        save: { spot in [spot.openedId ?? "", spot.focusedId ?? "", spot.focusedIndex] },
        restore: { saved in
            guard saved.count == 3, let opened = saved[0] as? String,
                let focused = saved[1] as? String, let index = saved[2] as? Int
            else { return nil }
            return ShelfSpot(
                openedId: opened.isEmpty ? nil : opened,
                focusedId: focused.isEmpty ? nil : focused,
                focusedIndex: index,
            )
        },
    )
}

func rememberShelfSpot(file: StaticString = #fileID, line: UInt = #line, column: UInt = #column)
    -> ShelfSpot
{
    rememberSaveable(saver: ShelfSpot.saver, file: file, line: line, column: column) { ShelfSpot() }
}

extension Modifier {
    /// On the row or grid: one focus group that, with `restores`, goes back to its last focused
    /// card. Moving with the D-pad after an OK means it opened nothing (a notice, say), so there is
    /// nothing to come back to, and focus isn't pulled to that card later.
    __consuming func shelfFocus(_ spot: ShelfSpot, restores: Bool = true) -> Modifier {
        let watched = onFocusChanged { state in spot.hasFocus = state.hasFocus }
            .onPreviewKeyEvent { event in
                if event.type == .keyDown && directionKeys.contains(event.key) {
                    spot.openedId = nil
                }
                return false
            }
        return (restores ? watched.focusRestorer() : watched).focusGroup()
    }

    /// On a card: remembers it. `requester` is `ShelfSpot.requester` on the card to go back to, and
    /// a spare one of the card's own on the others, so the chain of modifiers keeps its shape.
    __consuming func cardFocus(
        _ spot: ShelfSpot,
        id: String,
        index: Int,
        requester: FocusRequester,
    ) -> Modifier {
        focusRequester(requester)
            .onFocusChanged { state in
                if state.isFocused { spot.focused(id, index: index) }
            }
    }
}

/// Focuses the card to go back to in a row, as the row comes on screen or gets a new `listState`
/// while it has focus. `ids`: the row's cards in order; `loops`: they repeat round and round.
/// Returns the list index of that card (`noCard`: none), for `cardFocus`.
@Composable
func rememberReturnCard(_ listState: LazyListState, _ spot: ShelfSpot, ids: [String], loops: Bool)
    -> Int
{
    let identity = ObjectIdentifier(listState)
    let wanted = remember(identity) { spot.openedId ?? (spot.hasFocus ? spot.focusedId : nil) }
    let card = remember(identity) { mutableStateOf(noCard) }
    LaunchedEffect(identity) { _ in
        guard let id = wanted, let index = ids.firstIndex(of: id) else { return }
        _ = try? await withFrameNanos { _ in }  // the list's first layout
        var target = index
        if loops {
            // The copy of it that's on screen, else the one in the round showing.
            let onScreen = listState.layoutInfo.visibleItemsInfo.first {
                $0.offset >= 0 && ids[$0.index % ids.count] == id
            }?
            .index
            target =
                onScreen
                ?? (listState.firstVisibleItemIndex - listState.firstVisibleItemIndex % ids.count
                    + index)
        }
        card.value = target
        await listState.showItem(target)
        _ = await spot.requester.requestWhenReady()
        // Entering the row, focusRestorer may have gone to the old position instead: ask again.
        _ = spot.requester.requestFocus()
        spot.openedId = nil
    }
    return card.value
}
