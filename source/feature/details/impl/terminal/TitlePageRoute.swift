import CoreNavigation
import CorePresenter
import CoreTerminalUI
import CoreUILogic
import FeatureDetailsApi
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A title's page beside a list: the presenter the app's own page has, drawn as text. `links`: the
/// title's links out of the app. `otherPictureLabel`: what ^T would do now. `keys`: told how to
/// play this title and whether it has episodes; nil for an episode's page.
@Composable
public func TitlePageRoute(
    _ details: Instantiator<MovieDetailsPresenter>,
    card: ShelfCard,
    links: any ExternalLinks,
    otherPictureLabel: String,
    keys: TitlePageKeys?,
    scroll: ScrollState,
    navigator: any Navigator,
    modifier: Modifier = .empty,
) {
    let page = rememberPresenter {
        details.instantiate(DetailsArguments(itemId: card.id, links: links))
    }
    .present(navigator: navigator)
    TitlePage(
        page.state,
        card: card,
        otherPictureLabel: otherPictureLabel,
        keys: keys,
        scroll: scroll,
        onEvent: page.eventSink,
        modifier: modifier,
    )
}
