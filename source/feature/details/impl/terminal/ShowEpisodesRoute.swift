import CoreNavigation
import CorePresenter
import CoreTerminalUI
import CoreUILogic
import FeatureDetailsApi
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A show opened from a list: its episodes take the list's place. The episodes and playing one are
/// the show's own page's (`MovieDetailsPresenter`, kept in the store this is composed in). `kept`:
/// the list's, for the episode rows and each episode's page. `useOtherPicture`: from now on Play
/// shows the video the other way. `onLeave`: back to the list.
@Composable
public func ShowEpisodesRoute(
    _ details: Instantiator<MovieDetailsPresenter>,
    show: ShelfCard,
    links: any ExternalLinks,
    otherPictureLabel: String,
    kept: TitleListKept,
    navigator: any Navigator,
    useOtherPicture: @escaping () -> Void,
    onLeave: @escaping () -> Void,
) {
    let page = rememberPresenter {
        details.instantiate(DetailsArguments(itemId: show.id, links: links))
    }
    .present(navigator: navigator)
    let notices = LocalNotices.current
    EpisodesPanels(
        state: page.state,
        show: show,
        kept: kept,
        onEvent: { event in
            switch event {
                case .play(let episode):
                    page.eventSink(
                        .cardClicked(.episodes, index: episode.place, id: episode.still.id)
                    )
                case .playTheOtherWay(let episode):
                    useOtherPicture()
                    page.eventSink(
                        .cardClicked(.episodes, index: episode.place, id: episode.still.id)
                    )
                case .leave: onLeave()
            }
        },
        episodePage: { card, scroll, modifier in
            TitlePageRoute(
                details,
                card: card,
                links: links,
                otherPictureLabel: otherPictureLabel,
                keys: nil,
                scroll: scroll,
                navigator: navigator,
                modifier: modifier,
            )
        },
    )
    if let notice = page.state.actions.notice {
        LaunchedEffect(notice) { _ in notices.show(notice) }
    }
}
