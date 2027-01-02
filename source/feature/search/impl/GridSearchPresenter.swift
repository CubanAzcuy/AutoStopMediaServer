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
        let query = rememberRetained(key: session) { mutableStateOf("") }
        // What the last search found, and for what (coming back doesn't search the same again).
        let searched = rememberRetained(key: session) { mutableStateOf(String?.none) }
        let found = rememberRetained(key: session) { mutableStateOf(ApiResultBox?.none) }
        let searching = remember { mutableStateOf(false) }
        // Why OK on a tile didn't play it.
        let notice = remember { mutableStateOf(String?.none) }
        // This screen is on its way out to the player: another OK must not go back again.
        let playerAsked = remember { mutableStateOf(false) }
        let watchTime = rememberWatchTime(
            library?.watchClock,
            session: session,
            navigator: navigator,
        )

        // Starts over whenever the words change, so an older search never answers for newer words.
        let words = query.value.trimmingCharacters(in: .whitespaces)
        if let library {
            let searchPlayableTitles = SearchPlayableTitles(
                library: library.repository,
                clock: library.watchClock,
            )
            StartedEffect([AnyHashable(words), AnyHashable(session)]) {
                searching.value = false
                if words == searched.value { return }
                if words.count < minLength {
                    searched.value = nil
                    found.value = nil
                    return
                }
                try? await Task.sleep(for: pause)
                if Task.isCancelled { return }
                searching.value = true
                let answer = await searchPlayableTitles(words)
                if Task.isCancelled { return }
                found.value = ApiResultBox(answer)
                searched.value = words
                searching.value = false
            }
        }

        let eventSink = rememberEventSink { (event: GridSearchEvent) in
            switch event {
                case .timeUpOk: watchTime.confirmTimeUp()
                case .queryChanged(let text): query.value = text
                case .play(let itemId):
                    if let library {
                        self.play(
                            itemId,
                            navigator: navigator,
                            clock: library.watchClock,
                            found: found.value,
                            notice: notice,
                            playerAsked: playerAsked,
                        )
                    }
                case .noticeClosed: notice.value = nil
                case .backClicked: navigator.back()
            }
        }

        let results = found.value?.items
        let message = self.messageOf(found: found.value, searching: searching.value)
        return Screen(
            GridSearchState(
                query: query.value,
                results: results.map { $0.map { gridCardOf($0, available: true) } },
                message: message,
                notice: notice.value,
                timeUp: watchTime.timeUp?.timeUpMessage,
            ),
            eventSink,
        )
    }

    /// In place of this screen (from where it stopped): done or Back, it's the grid.
    private func play(
        _ itemId: String,
        navigator: any Navigator,
        clock: any WatchClock,
        found: ApiResultBox?,
        notice: MutableState<String?>,
        playerAsked: MutableState<Bool>,
    ) {
        guard !playerAsked.value, let item = found?.items?.first(where: { $0.id == itemId }) else {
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
