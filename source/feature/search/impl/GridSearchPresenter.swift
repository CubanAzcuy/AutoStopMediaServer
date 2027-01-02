import CoreBasics
import CoreNavigation
import CorePresenter
import CoreUILogic
import DataLibraryApi
import FeatureMainApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// Typing pauses this long before it searches.
private let pause: Duration = .milliseconds(400)
/// Shortest search.
private let minLength = 2

/// What the presenter keeps between compositions.
private struct GridSearchStates {
    let query: MutableState<String>
    /// What the last search found, and for what (coming back doesn't search the same again).
    let searched: MutableState<String?>
    let found: MutableState<ApiResultBox?>
    let searching: MutableState<Bool>
    /// Why OK on a tile didn't play it.
    let notice: MutableState<String?>
    /// This screen is on its way out to the player: another OK must not go back again.
    let playerAsked: MutableState<Bool>
}

/// The grid look's search: as you type (after a short pause), what matches, as posters: movies and
/// episodes as they are, a show as its episodes (so OK always plays). Only what can play now (the
/// age limit and, timed, the time left, as everywhere). OK plays it in place of this screen, so
/// when it's done (or Back) it's the grid again.
@Instantiable
public struct GridSearchPresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager
    @Received private let libraryProviders: any LibraryProviders

    public init(signInManager: any SignInManager, libraryProviders: any LibraryProviders) {
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<GridSearchState, GridSearchEvent> {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let library = graph.map { libraryProviders.library(for: $0) }
        let states = self.rememberStates(session: session)
        let watchTime = rememberWatchTime(
            library?.watchClock,
            session: session,
            navigator: navigator,
        )

        if let library {
            self.Searches(library, session: session, states: states)
        }

        let eventSink = rememberEventSink { (event: GridSearchEvent) in
            self.handle(
                event,
                navigator: navigator,
                library: library,
                states: states,
                watchTime: watchTime,
            )
        }

        let found = states.found.value
        return Screen(
            GridSearchState(
                query: states.query.value,
                results: found?.items.map { $0.map { gridCardOf($0, available: true) } },
                message: self.messageOf(found: found, searching: states.searching.value),
                notice: states.notice.value,
                timeUp: watchTime.timeUp?.timeUpMessage,
            ),
            eventSink,
        )
    }

    @Composable
    private func rememberStates(session: ObjectIdentifier?) -> GridSearchStates {
        let query = rememberRetained(key: session) { mutableStateOf("") }
        let searched = rememberRetained(key: session) { mutableStateOf(String?.none) }
        let found = rememberRetained(key: session) { mutableStateOf(ApiResultBox?.none) }
        let searching = remember { mutableStateOf(false) }
        let notice = remember { mutableStateOf(String?.none) }
        let playerAsked = remember { mutableStateOf(false) }
        return GridSearchStates(
            query: query,
            searched: searched,
            found: found,
            searching: searching,
            notice: notice,
            playerAsked: playerAsked,
        )
    }

    /// Starts over whenever the words change, so an older search never answers for newer words.
    @Composable
    private func Searches(
        _ library: SessionLibrary,
        session: ObjectIdentifier?,
        states: GridSearchStates,
    ) {
        let words = states.query.value.trimmingCharacters(in: .whitespaces)
        let searchPlayableTitles = SearchPlayableTitles(
            library: library.repository,
            clock: library.watchClock,
        )
        StartedEffect([AnyHashable(words), AnyHashable(session)]) {
            states.searching.value = false
            if words == states.searched.value { return }
            if words.count < minLength {
                states.searched.value = nil
                states.found.value = nil
                let value =
                return value
            }
            try? await Task.sleep(for: pause)
            if Task.isCancelled { return }
            states.searching.value = true
            let answer = await searchPlayableTitles(words)
            if Task.isCancelled { return }
            states.found.value = ApiResultBox(answer)
            states.searched.value = words
            states.searching.value = false
        }
    }

    private func handle(
        _ event: GridSearchEvent,
        navigator: any Navigator,
        library: SessionLibrary?,
        states: GridSearchStates,
        watchTime: WatchTime,
    ) {
        switch event {
            case .timeUpOk: watchTime.confirmTimeUp()
            case .queryChanged(let text): states.query.value = text
            case .play(let itemId):
                if let library {
                    play(itemId, navigator: navigator, clock: library.watchClock, states: states)
                }
            case .noticeClosed: states.notice.value = nil
            case .backClicked: navigator.back()
        }
    }

    /// In place of this screen (from where it stopped): done or Back, it's the grid.
    private func play(
        _ itemId: String,
        navigator: any Navigator,
        clock: any WatchClock,
        states: GridSearchStates,
    ) {
        let notice = states.notice
        let playerAsked = states.playerAsked
        guard !playerAsked.value,
            let item = states.found.value?.items?.first(where: { $0.id == itemId })
        else {
            return
        }
        // The time left has gone down since this was found.
        notice.value = refusalOf(item, clock: clock)
        if notice.value == nil {
            playerAsked.value = true
            navigator.back()
            navigator.push(TitlePlayer(itemId: item.id, startMs: startMsOf(item)))
        }
    }

    /// What stands in place of the tiles; nil when there are some.
    private func messageOf(found: ApiResultBox?, searching: Bool) -> String? {
        if searching && found?.items == nil {
            "Looking…"
        } else if let error = found?.error {
            "Couldn't search: \(error)"
        } else if let results = found?.items {
            results.isEmpty ? "Nothing called that" : nil
        } else {
            "Type a name: a film, a show, an episode"
        }
    }
}

/// The last answer, as state can hold it.
struct ApiResultBox: Equatable {
    var items: [MediaItem]?
    var error: String?

    init(_ answer: ApiResult<[MediaItem]>) {
        switch answer {
            case .content(let found): items = found
            case .error(let failure): error = failure.message
        }
    }
}
