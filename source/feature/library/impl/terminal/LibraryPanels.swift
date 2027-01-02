import CorePresenter
import CoreTerminalUI
import SdkApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The library's list as the three panels: what the presenter has, as rows.
@Composable
func LibraryPanels(
    _ state: LibraryState,
    type: LibraryType,
    place: TitleListPlace,
    titles: TitleSlots,
    eventSink: EventSink<LibraryEvent>,
) {
    var rows = ListRows(
        title: nameOf(type),
        nothing: state.find.isEmpty ? "Nothing here yet." : "Nothing matches “\(state.find)”.",
    )
    switch state.stage {
        case .loading(let message): rows.waiting = "Loading \(message.destination)…"
        case .failed(let reason):
            rows.failure = reason
            rows.failureHint = "^R tries again"
        case .loaded(let cards, _): rows.cards = cards
    }
    let find = FindBox(
        title: "Find",
        text: state.find,
        placeholder: "type to find a title",
        onChange: { eventSink(.findChanged($0)) },
    )
    // Every row of Shows is a show: Enter opens its episodes without asking its page.
    TitleListPanels(rows, find: find, place: place, titles: titles, opensEveryRow: type == .shows) {
        event in
        guard event.key == .control("r") else { return false }
        eventSink(.retryClicked)
        return true
    }
}

private func nameOf(_ type: LibraryType) -> String {
    switch type {
        case .movies: "Movies"
        case .shows: "Shows"
    }
}
