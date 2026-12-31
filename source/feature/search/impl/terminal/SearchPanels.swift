import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Search: the box at the bottom is what is searched for. Everything said here is the presenter's: what it is doing, what it found,
/// what the model heard, why something can't play. Ask AI is a key only when the presenter offers it.
@Composable
func SearchPanels(_ state: SearchState, place: TitleListPlace, titles: TitleSlots, eventSink send: EventSink<SearchEvent>) {
    // Typed, and the results for it are not here yet: Enter searches at once. With them here, or after moving in the list, Enter is the row's.
    let typed = remember { mutableStateOf(false) }
    LaunchedEffect(state.results?.heading, state.results?.cards.map(\.id), state.error) { _ in typed.value = false }

    var rows = ListRows(title: state.results?.heading ?? "Search", nothing: state.results?.nothingFound ?? "Type what to look for.")
    rows.cards = state.results?.cards ?? []
    rows.waiting = state.working
    rows.failure = state.working == nil ? state.error : nil
    rows.notes = [state.results?.heard, state.results?.guesses, state.modelNote].compactMap { $0 }
    if let ask = state.askModel { rows.notes.append("^A  \(ask)") }

    let find = FindBox(title: "Search", text: state.query, placeholder: "type what to search for",
                       onChange: {
                           typed.value = true
                           send(.queryChanged($0, submitted: false))
                       },
                       onEnter: {
                           guard typed.value else { return false }
                           typed.value = false
                           send(.queryChanged(state.query, submitted: true))
                           return true
                       })
    Box(Modifier.weight(1).fillMaxWidth()) {
        Column(Modifier.fillMaxSize()) {
            TitleListPanels(rows, find: find, place: place, titles: titles, opensEveryRow: false) { event in
                switch event.key {
                case .up, .down, .pageUp, .pageDown: typed.value = false
                case .control("a"):
                    guard state.askModel != nil else { return false }
                    typed.value = false
                    send(.askModelClicked)
                    return true
                default: break
                }
                return false
            }
        }
        // What the presenter has to say before anything else goes on; Enter or Escape is its OK.
        if let timeUp = state.timeUp {
            NoticeDialog("Time's up", timeUp, onOk: { send(.timeUpOk) })
        } else if let notice = state.notice {
            NoticeDialog("Can't play this now", notice, onOk: { send(.noticeClosed) })
        }
    }
}
