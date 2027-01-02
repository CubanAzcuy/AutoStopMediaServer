import CorePresenter
import CoreUI
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// How much of the width the description takes (the rest of the header uses all of it).
private let overviewWidth: CGFloat = 0.55

/// The loaded page with the backdrop at the top right, the header and the shelves: the TV style,
/// and what every form without its own version draws.
@Composable
func DetailsBody(
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    opener: SheetOpener,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
    onOpenPlayback: @escaping (PlaybackSetting) -> Void,
) {
    Box(Modifier.empty.fillMaxSize()) {
        TitleBackdrop(info.backdropUrl, modifier: Modifier.empty.align(.topEnd))
        DetailsList(
            info,
            state: state,
            hazeState: hazeState,
            opener: opener,
            onEvent: onEvent,
            onOpenPlayback: onOpenPlayback,
        )
    }
}

/// The header, then a row per shelf. Scrolls by section: focus anywhere in the header shows the
/// page from the very top, focus in a shelf scrolls the whole shelf (title, cards, captions) in.
@Composable
private func DetailsList(
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    opener: SheetOpener,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
    onOpenPlayback: @escaping (PlaybackSetting) -> Void,
) {
    let listState = rememberLazyListState()
    let bottom = screenSidePadding() + WindowInsets.navigationBars.asPaddingValues().bottom
    TopBarFollowsList(listState)
    // No automatic scrolling: each section scrolls itself into place when focused (scrollsTo).
    CompositionLocalProvider(LocalBringIntoViewSpec.provides(noScroll)) {
        RestsHoverWhileScrolling(listState, scrolling: { listState.isScrollInProgress }) {
            LazyColumn(
                Modifier.empty.fillMaxSize(),
                state: listState,
                contentPadding: EdgeInsets(left: 0, top: 0, right: 0, bottom: bottom),
            ) { list in
                list.item(key: "header", contentType: "header") {
                    Header(
                        info,
                        state: state,
                        hazeState: hazeState,
                        opener: opener,
                        onEvent: onEvent,
                        onOpenPlayback: onOpenPlayback,
                        modifier: Modifier.empty.scrollsTo(listState, index: 0),
                    )
                }
                list.itemsIndexed(
                    state.shelves,
                    key: { _, row in AnyHashable(row.shelf) },
                    contentType: { _, row in shelfContentType(row.content) },
                ) { index, row in
                    Box(Modifier.empty.padding(top: 16).scrollsTo(listState, index: index + 1)) {
                        MovieShelf(row, onEvent: onEvent)
                    }
                }
            }
        }
    }
}

/// The top of the page: title art, facts, overview, what will play, buttons.
@Composable
private func Header(
    _ info: MovieItemInfo,
    state: MovieDetailsState,
    hazeState: HazeState,
    opener: SheetOpener,
    onEvent: @escaping (MovieDetailsEvent) -> Void,
    onOpenPlayback: @escaping (PlaybackSetting) -> Void,
    modifier: Modifier = .empty,
) {
    let facts = remember { FocusRequester() }
    let description = remember { FocusRequester() }
    let chips = remember { FocusRequester() }
    let edge = screenSidePadding()
    // On a Mac the column begins at the window's top: the room for Back is the line of the window's
    // buttons.
    let top =
        windowButtonsLine() == nil
        ? max(edge + WindowInsets.statusBars.asPaddingValues().top, windowButtonsInset().top) : 0
    // Only the description keeps to the left part of the screen (lines that long are hard to read);
    // the facts, what will play and the buttons spread across, so nothing gets squeezed.
    Column(modifier.padding(start: edge, top: top, end: edge, bottom: 24), spacing: 14) {
        HeaderBackSlot(columnStart: edge) { BackButtonRoom() }
        TitleArt(info.title, info.logoUrl)
        MovieFacts(info, state: state, modifier: Modifier.empty.focusRequester(facts)) { event in
            opener.opening(facts)
            onEvent(event)
        }
        if let overview = info.overview {
            TitleDescription(
                overview,
                onShowAll: {
                    opener.opening(description)
                    onEvent(.overviewClicked)
                },
                modifier: Modifier.empty.focusRequester(description).fillMaxWidth(overviewWidth),
            )
        }
        PlaybackRow(
            state.playback,
            opener: opener,
            onOpen: onOpenPlayback,
            requester: chips,
            modifier: Modifier.empty.focusRequester(chips),
        )
        ActionButtons(
            state.actions.buttons,
            hazeState: hazeState,
            opener: opener,
            onClick: { onEvent(.buttonClicked($0)) },
        )
        MovieNotice(state.actions.notice)
    }
}

/// What will play: 4K HDR10 (HEVC)  🔈 English (DTS 5.1)  ▭ Off
/// A show has none (its episodes have the files).
@Composable
private func PlaybackRow(
    _ playback: PlaybackChoices,
    opener: SheetOpener,
    onOpen: @escaping (PlaybackSetting) -> Void,
    requester: FocusRequester,
    modifier: Modifier = .empty,
) {
    if playback.hasPick {
        PlaybackChips(
            playback,
            onOpen: { setting in
                opener.opening(requester)
                onOpen(setting)
            },
            modifier: modifier.focusGroup(),
        )
    }
}
