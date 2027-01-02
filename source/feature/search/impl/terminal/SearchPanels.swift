import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Search: the box at the bottom is what is searched for. Everything said here is the presenter's:
/// what it is doing, what it found, what the model heard, why something can't play. Ask AI is a key
/// only when the presenter offers it.
@Composable
func SearchPanels(
    _ state: SearchState,
    place: TitleListPlace,
    titles: TitleSlots,
    eventSink send: EventSink<SearchEvent>,
) {
    // Typed, and the results for it are not here yet: Enter searches at once. With them here, or
    // after moving in the list, Enter is the row's.
    let typed = remember { mutableStateOf(false) }
    LaunchedEffect(state.results?.heading, state.results?.cards.map(\.id), state.error) { _ in
        typed.value = false
    }

    let rows = searchRows(state)
    let find = findBox(state.query, typed: typed, send: send)
    Box(Modifier.weight(1).fillMaxWidth()) {
        Column(Modifier.fillMaxSize()) {
            TitleListPanels(rows, find: find, place: place, titles: titles, opensEveryRow: false) {
                event in
                takes(event.key, asks: state.askModel != nil, typed: typed, send: send)
            }
        }
        SearchNotice(state, eventSink: send)
    }
}

/// The rows of the list, and what is said above them.
private func searchRows(_ state: SearchState) -> ListRows {
    var rows = ListRows(
        title: state.results?.heading ?? "Search",
        nothing: state.results?.nothingFound ?? "Type what to look for.",
    )
    rows.cards = state.results?.cards ?? []
    rows.waiting = state.working
    rows.failure = state.working == nil ? state.error : nil
    rows.notes = [state.results?.heard, state.results?.guesses, state.modelNote].compactMap { $0 }
    if let ask = state.askModel { rows.notes.append("^A  \(ask)") }
    return rows
}

private func findBox(_ query: String, typed: MutableState<Bool>, send: EventSink<SearchEvent>)
    -> FindBox
{
    FindBox(
        title: "Search",
        text: query,
        placeholder: "type what to search for",
        onChange: {
            typed.value = true
            send(.queryChanged($0, submitted: false))
        },
        onEnter: {
            guard typed.value else { return false }
            typed.value = false
            send(.queryChanged(query, submitted: true))
            return true
        },
    )
}

/// Whether the key is used here, before the list has it.
private func takes(
    _ key: Key,
    asks: Bool,
    typed: MutableState<Bool>,
    send: EventSink<SearchEvent>,
) -> Bool {
    switch key {
        case .up, .down, .pageUp, .pageDown: typed.value = false
        case .control("a"):
            guard asks else { return false }
            typed.value = false
            send(.askModelClicked)
            return true
        default: break
    }
    return false
}

/// What the presenter has to say before anything else goes on; Enter or Escape is its OK.
@Composable
private func SearchNotice(_ state: SearchState, eventSink send: EventSink<SearchEvent>) {
    if let timeUp = state.timeUp {
        NoticeDialog("Time's up", timeUp, onOk: { send(.timeUpOk) })
    } else if let notice = state.notice {
        NoticeDialog("Can't play this now", notice, onOk: { send(.noticeClosed) })
    }
}
