import CoreNavigation
import CorePresenter
import CoreTerminalUI
import SafeDI
import SdkApi
import SwiftMultiplatformRuntime

/// Movies or Shows as a list of titles, narrowed by the find box as the presenter does. `place`:
/// what the screen around the list tells it. `titles`: a title's page and an opened show, drawn by
/// their own feature.
@Composable
public func LibraryRoute(
    _ presenters: Instantiator<LibraryPresenter>,
    type: LibraryType,
    navigator: any Navigator,
    place: TitleListPlace,
    titles: TitleSlots,
) {
    let screen = rememberPresenter { presenters.instantiate(type) }.present(navigator: navigator)
    LibraryPanels(
        screen.state,
        type: type,
        place: place,
        titles: titles,
        eventSink: screen.eventSink,
    )
}
