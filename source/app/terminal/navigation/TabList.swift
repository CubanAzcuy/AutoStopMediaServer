import CoreNavigation
import CoreTerminalUI
import FeatureDetailsImpl
import FeatureLibraryImpl
import FeatureMainImpl
import FeatureSearchImpl
import SwiftMultiplatformRuntime

/// The list of one tab of the signed-in screen, as its feature's route.
@Composable
func TabList(
    _ wiring: TerminalWiring,
    tab: BrowseTab,
    place: TitleListPlace,
    navigator: any Navigator,
) {
    let titles = titleSlots(wiring, navigator: navigator)
    switch tab {
        case .movies:
            LibraryRoute(
                wiring.library,
                type: .movies,
                navigator: navigator,
                place: place,
                titles: titles,
            )
        case .shows:
            LibraryRoute(
                wiring.library,
                type: .shows,
                navigator: navigator,
                place: place,
                titles: titles,
            )
        case .search:
            SearchRoute(wiring.search, navigator: navigator, place: place, titles: titles)
    }
}

/// What a list draws of a title, which is the details feature's: the page beside the list, and a
/// show's episodes in the list's place.
private func titleSlots(_ wiring: TerminalWiring, navigator: any Navigator) -> TitleSlots {
    let links = BrowserLinks(opener: wiring.links)
    let playing = wiring.playing
    return TitleSlots(
        page: { card, keys, scroll, modifier in
            TitlePageRoute(
                wiring.details,
                card: card,
                links: links,
                otherPictureLabel: playing.otherPictureLabel,
                keys: keys,
                scroll: scroll,
                navigator: navigator,
                modifier: modifier,
            )
        },
        show: { show, kept, onLeave in
            ShowEpisodesRoute(
                wiring.details,
                show: show,
                links: links,
                otherPictureLabel: playing.otherPictureLabel,
                kept: kept,
                navigator: navigator,
                useOtherPicture: { playing.useOtherPicture() },
                onLeave: onLeave,
            )
        },
        useOtherPicture: { playing.useOtherPicture() },
    )
}
