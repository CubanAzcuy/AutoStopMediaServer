import CoreNavigation
import CorePresenter
import FeatureSearchImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Search: the box at the bottom is what is searched for, across movies and shows. Everything said here is the presenter's: what it is
/// doing, what it found, what the model heard, why something can't play. Ask AI is a key only when the presenter offers it.
@Composable
func SearchTab(_ parts: HourGlassParts, kept: BrowseKept, navigator: any Navigator, toTab: @escaping (BrowseTab) -> Void) {
    let screen = rememberPresenter(parts.search).present(navigator: navigator)
    let state = screen.state
    let send = screen.eventSink
    // Typed, and the results for it are not here yet: Enter searches at once. With them here, or after moving in the list, Enter is the row's.
    let typed = remember { mutableStateOf(false) }
    LaunchedEffect(state.results?.heading, state.results?.cards.map(\.id), state.error) { _ in typed.value = false }

    var rows = BrowseRows(title: state.results?.heading ?? "Search", nothing: state.results?.nothingFound ?? "Type what to look for.")
    rows.cards = state.results?.cards ?? []
    rows.waiting = state.working
    rows.failure = state.working == nil ? state.error : nil
    rows.notes = [state.results?.heard, state.results?.guesses, state.modelNote].compactMap { $0 }
    if let ask = state.askModel { rows.notes.append("^A  \(ask)") }

    let find = FindBox(text: state.query, placeholder: "type what to search for",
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
            BrowsePanels(parts, tab: .search, kept: kept, rows: rows, find: find, navigator: navigator, toTab: toTab, opensEveryRow: false) { event in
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
            SaidOver("Time's up", timeUp, onOk: { send(.timeUpOk) })
        } else if let notice = state.notice {
            SaidOver("Can't play this now", notice, onOk: { send(.noticeClosed) })
        }
    }
}

/// A box over the screen with something to read and one answer.
@Composable
private func SaidOver(_ title: String, _ words: String, onOk: @escaping () -> Void) {
    Dialog(title) {
        Column(spacing: 1) {
            Text(words)
            // Every key is this box's while it shows; Enter, Space and Escape are its OK.
            let keys: (KeyEvent) -> Bool = { event in
                if event.key == .enter || event.key == .escape || event.key == .character(" ") { onOk() }
                return true
            }
            Text("enter  OK", modifier: Modifier.focusedWhenShown().focusable().onKeyEvent(keys), style: .dim)
        }
    }
}
