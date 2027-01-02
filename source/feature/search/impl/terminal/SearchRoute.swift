import CoreNavigation
import CorePresenter
import CoreTerminalUI
import SafeDI
import SwiftMultiplatformRuntime

/// Search across movies and shows, as a list of titles. `place`: what the screen around the list
/// tells it. `titles`: a title's page and an opened show, drawn by their own feature.
@Composable
public func SearchRoute(
    _ presenter: Instantiator<SearchPresenter>,
    navigator: any Navigator,
    place: TitleListPlace,
    titles: TitleSlots,
) {
    let screen = rememberPresenter { presenter.instantiate() }.present(navigator: navigator)
    SearchPanels(screen.state, place: place, titles: titles, eventSink: screen.eventSink)
}
