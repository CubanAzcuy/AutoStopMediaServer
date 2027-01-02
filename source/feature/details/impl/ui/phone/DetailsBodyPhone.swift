import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The phone's page: the same parts down the screen, what will play as lines (a row of chips
/// doesn't fit), then the shelves. `opener` is the TV style's.
@Composable
func DetailsBodyPhone(
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    opener: SheetOpener,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
    onOpenPlayback: @escaping (PlaybackSetting) -> Void,
) {
    let side = screenSidePadding()
    let bottom = WindowInsets.navigationBars.asPaddingValues().bottom + 24
    let listState = rememberLazyListState()
    TopBarFollowsList(listState)
    LazyColumn(
        Modifier.empty.fillMaxSize(),
        state: listState,
        contentPadding: EdgeInsets(left: 0, top: 0, right: 0, bottom: bottom),
        verticalArrangement: .spacedBy(14),
    ) { list in
        topItems(list, info, state: state, hazeState: hazeState, onEvent: onEvent)
        if let overview = info.overview {
            list.item(key: "overview", contentType: "overview") {
                TitleDescription(
                    overview,
                    onShowAll: { onEvent(.overviewClicked) },
                    modifier: Modifier.empty.padding(horizontal: side - 6).fillMaxWidth(),
                )
            }
        }
        if state.playback.hasPick {
            list.item(key: "playback", contentType: "playback") {
                PlaybackSummary(
                    state.playback,
                    onOpen: onOpenPlayback,
                    modifier: Modifier.empty.padding(horizontal: side - 14),
                )
            }
        }
        list.itemsIndexed(
            state.shelves,
            key: { _, row in AnyHashable(row.shelf) },
            contentType: { _, row in shelfContentType(row.content) },
        ) { _, row in
            MovieShelf(row, onEvent: onEvent)
        }
    }
}

/// The art, the facts and the buttons.
@MainActor
private func topItems(
    _ list: LazyListScope,
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
) {
    list.item(key: "title", contentType: "title") { PhoneTitle(info) }
    list.item(key: "facts", contentType: "facts") {
        Box(Modifier.empty.padding(horizontal: screenSidePadding())) {
            MovieFacts(info, state: state, onEvent: onEvent)
        }
    }
    list.item(key: "buttons", contentType: "buttons") {
        Column(Modifier.empty.padding(horizontal: screenSidePadding()), spacing: 10) {
            PhoneButtons(
                state.actions.buttons,
                hazeState: hazeState,
                onClick: { onEvent(.buttonClicked($0)) },
            )
            MovieNotice(state.actions.notice)
        }
    }
}
