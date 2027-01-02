import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

func shelfContentType(_ content: ShelfContent) -> String {
    switch content {
        case .people: "people"
        case .stills: "stills"
        case .titles: "titles"
    }
}

/// A shelf in the row made for what it holds: faces, stills, or title cards like Home's.
@Composable
func MovieShelf(_ row: DetailsShelfRow, onEvent: @escaping (MovieDetailsEvent) -> Void) {
    let title = titleOf(row.shelf)
    switch row.content {
        case .people(let people):
            PeopleRow(
                title,
                people,
                onClick: { person in
                    onEvent(
                        .cardClicked(
                            row.shelf,
                            index: people.firstIndex(of: person) ?? 0,
                            id: person.id,
                        )
                    )
                },
            )
        case .stills(let stills):
            StillRow(
                title,
                stills,
                onClick: { still in
                    onEvent(
                        .cardClicked(
                            row.shelf,
                            index: stills.firstIndex(of: still) ?? 0,
                            id: still.id,
                        )
                    )
                },
            )
        case .titles(let titles):
            PosterShelf(
                title,
                titles,
                onClick: { onEvent(.itemClicked($0.id)) },
                changesBackdrop: false,
            )
    }
}

/// Focusable only when OK would open something: a review's breakdown, or (the owner) linking one.
@Composable
func MovieFacts(
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    modifier: Modifier = .empty,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
) {
    if state.commonSense != nil || state.canLinkReview {
        FactsLine(
            info,
            review: state.commonSense,
            ownAge: state.ownAge,
            modifier: modifier,
            onCommonSense: { onEvent(.commonSenseClicked) },
        )
    } else {
        FactsRow(info, review: state.commonSense, ownAge: state.ownAge)
    }
}

/// A short message after a button failed.
@Composable
func MovieNotice(_ notice: String?) {
    if let notice {
        BasicText(
            notice,
            style: LocalAppTypography.current.bodyMedium.copy(
                color: onBackgroundColor().copy(alpha: 0.8)
            ),
        )
    }
}

private func titleOf(_ shelf: DetailsShelf) -> String {
    switch shelf {
        case .episodes: "Episodes"
        case .castAndCrew: "Cast & crew"
        case .chapters: "Chapters"
        case .extras: "Extras"
        case .moreLikeThis: "More like this"
    }
}
