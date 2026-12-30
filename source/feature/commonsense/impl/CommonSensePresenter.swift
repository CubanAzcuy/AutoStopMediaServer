import CoreNavigation
import CorePresenter
import FeatureMainApi
import CoreBasics
import IntegrationsCommonSenseApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// The ages that can be set by hand.
private let ownAges = Array(2 ... 18)

/// Which sheet is open, and for which title.
private enum Sheet: Equatable {
    case actions(itemId: String)
    case address(itemId: String, address: String, notice: String?)
    case age(itemId: String)

    var itemId: String {
        switch self {
        case .actions(let itemId), .address(let itemId, _, _), .age(let itemId): itemId
        }
    }
}

/// A page linked by hand that's being read (`request` counts the asks); `seenReading`: it has been seen going, so how it ends is this one's.
private struct PendingPage: Equatable {
    var itemId: String
    var request: Int
    var seenReading = false
}

/// What the page keeps.
private struct Kept: Equatable {
    var titles: [RatedTitle]?
    /// Only titles matching the search text and the kind are listed.
    var query = ""
    var kind = TitleKind.all
    var sheet: Sheet?
    var notice: String?
    var pendingPage: PendingPage?
    var requests = 0
}

/// Common Sense for the owner's library: Sync now (in the background, following its progress), the titles a sync couldn't find, and every title.
/// Picking any title offers:
/// - its review's address, read in the background (taken whatever its year): the fix for a title that wasn't found, or was matched to the wrong
///   review;
/// - an age of your own, when you disagree (it wins over Common Sense and the rating), or going back to theirs.
/// All of it is the owner's: for a sub account, what would change a rating does nothing.
@Instantiable
public struct CommonSensePresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager
    @Received private let commonSenseProviders: any CommonSenseProviders

    public init(signInManager: any SignInManager, commonSenseProviders: any CommonSenseProviders) {
        self.signInManager = signInManager
        self.commonSenseProviders = commonSenseProviders
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<CommonSenseState, CommonSenseEvent> {
        let graph = rememberSignedIn(signInManager)
        let session = graph.map { ObjectIdentifier($0) }
        let commonSense = graph.map { commonSenseProviders.commonSense(for: $0) }
        let kept = rememberRetained(key: session) { mutableStateOf(Kept()) }
        let progress = remember(session) { mutableStateOf(commonSense?.sync.progress ?? .idle) }

        if let commonSense {
            StartedEffect([AnyHashable("titles"), AnyHashable(session)]) {
                for await rated in commonSense.ratings.library() {
                    guard !Task.isCancelled else { return }
                    kept.value.titles = rated
                }
            }
            StartedEffect([AnyHashable("progress"), AnyHashable(session)]) {
                for await now in commonSense.sync.observeProgress() {
                    guard !Task.isCancelled else { return }
                    progress.value = now
                }
            }
            let reading = kept.value.pendingPage.map { [AnyHashable($0.itemId), AnyHashable($0.request)] }
            WhileSetEffect(reading, key: session) { _ in
                guard let itemId = kept.value.pendingPage?.itemId else { return }
                for await lookup in commonSense.sync.pageLookup(itemId: itemId) {
                    guard !Task.isCancelled else { return }
                    kept.value = heard(lookup, kept: kept.value)
                }
            }
        }

        let eventSink = rememberEventSink { (event: CommonSenseEvent) in
            if event == .backPressed {
                navigator.back()
                return
            }
            guard let graph, let commonSense else { return }
            if case .subAccount = graph.active, changesRatings(event) { return }
            switch event {
            case .syncClicked: commonSense.sync.start()
            case .queryChanged(let query): kept.value.query = query
            case .kindPicked(let kind): kept.value.kind = kind
            case .titleClicked(let itemId): kept.value.sheet = .actions(itemId: itemId)
            // The review it's linked to, or the likeliest page.
            case .linkReviewClicked:
                if let title = openTitle(kept.value) {
                    let address = title.reviewUrl ?? commonSenseReviewUrl(title.title, show: title.isShow)
                    kept.value.sheet = .address(itemId: title.itemId, address: address, notice: nil)
                }
            case .setAgeClicked:
                if let open = kept.value.sheet { kept.value.sheet = .age(itemId: open.itemId) }
            // Sets (or clears) the open title's own age, and closes the sheet.
            case .clearAgeClicked, .agePicked:
                guard let open = kept.value.sheet else { return }
                let age: Int? = if case .agePicked(let picked) = event { picked } else { nil }
                let name = openTitle(kept.value)?.title ?? "It"
                Task { @MainActor in
                    let saved: Void? = try? await commonSense.ratings.setOwnAge(itemId: open.itemId, age: age)
                    var next = kept.value
                    next.sheet = nil
                    next.notice = saved == nil ? "Couldn't save the age"
                        : age.map { "\(name) is set to \($0)+" } ?? "\(name) uses Common Sense's age again"
                    kept.value = next
                }
            case .addressChanged(let address):
                if case .address(let itemId, _, _) = kept.value.sheet {
                    kept.value.sheet = .address(itemId: itemId, address: address, notice: nil)
                }
            // A review address is read in the background; anything else says what's wanted.
            case .lookUpClicked:
                guard case .address(let itemId, let typed, _) = kept.value.sheet else { return }
                if let address = normalizedReviewUrl(typed) {
                    commonSense.sync.linkPage(itemId: itemId, pageUrl: address)
                    var next = kept.value
                    let name = openTitle(next)?.title ?? "it"
                    next.requests += 1
                    next.pendingPage = PendingPage(itemId: itemId, request: next.requests)
                    next.sheet = nil
                    next.notice = "Looking up \(name)'s review: it updates here when it's read"
                    kept.value = next
                } else {
                    kept.value.sheet = .address(itemId: itemId, address: typed,
                                                notice: "That isn't a review page: it looks like commonsensemedia.org/movie-reviews/…")
                }
            case .sheetClosed: kept.value.sheet = nil
            case .backPressed: break
            }
        }

        return Screen(stateOf(kept.value, progress: progress.value), eventSink)
    }

    private func stateOf(_ kept: Kept, progress: SyncProgress) -> CommonSenseState {
        let titles = kept.titles ?? []
        let shown = titles.filter { matches($0, query: kept.query, kind: kept.kind) }
        let open = openTitle(kept)
        var state = CommonSenseState(loading: kept.titles == nil, syncDetail: syncDetailOf(progress, titles: titles), query: kept.query,
                                     kind: kept.kind, couldNotFind: shown.filter { $0.state == .notFound }.map(lineOf),
                                     allTitles: shown.map(lineOf), sortNames: shown.map(\.sortName), notice: kept.notice)
        switch kept.sheet {
        case .actions: state.titleSheet = open.map(sheetOf)
        case .address(_, let address, let notice): state.linkSheet = LinkSheet(title: open?.title ?? "", address: address, notice: notice)
        case .age: state.agePicker = OwnAgePicker(title: "\(open?.title ?? ""): your age", ages: ownAges, selected: open?.ownAge)
        case nil: break
        }
        return state
    }

    /// Whether `event` starts a lookup or sets an age.
    private func changesRatings(_ event: CommonSenseEvent) -> Bool {
        switch event {
        case .syncClicked, .lookUpClicked, .clearAgeClicked, .agePicked: true
        default: false
        }
    }

    /// What the page keeps after news of the page being read. A failure or success from before this lookup was seen reading is an older one's:
    /// ignored.
    private func heard(_ lookup: PageLookup, kept: Kept) -> Kept {
        guard var pending = kept.pendingPage else { return kept }
        var next = kept
        if lookup == .reading {
            pending.seenReading = true
            next.pendingPage = pending
        } else if pending.seenReading {
            next.pendingPage = nil
            if case .failed(let reason) = lookup { next.notice = "Couldn't read that page: \(reason)" }
        }
        return next
    }

    private func openTitle(_ kept: Kept) -> RatedTitle? {
        guard let itemId = kept.sheet?.itemId else { return nil }
        return kept.titles?.first { $0.itemId == itemId }
    }

    /// Whether it's of `kind` and its title has `query` in it (any case, accents ignored).
    private func matches(_ title: RatedTitle, query: String, kind: TitleKind) -> Bool {
        let rightKind = switch kind {
        case .all: true
        case .movies: !title.isShow
        case .shows: title.isShow
        }
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return rightKind && (words.isEmpty || plain(title.title).contains(plain(words)))
    }

    private func plain(_ words: String) -> String {
        String(String.UnicodeScalarView(words.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            $0.properties.generalCategory != .nonspacingMark
        })).lowercased()
    }

    /// The age in use for the title and where it comes from, then what can be done.
    private func sheetOf(_ title: RatedTitle) -> TitleSheet {
        let summary = if let ownAge = title.ownAge {
            "Set by you to \(ownAge)+" + (title.age.map { " (Common Sense says \($0)+)" } ?? "")
        } else if let age = title.age {
            "Common Sense says \(age)+"
        } else if let ratingAge = officialRatingAge(title.officialRating) {
            "Rated \(title.officialRating ?? ""): \(ratingAge)+ (not on Common Sense yet)"
        } else {
            "No age yet: hidden from age-limited accounts"
        }
        var actions = [SheetAction(label: title.reviewUrl != nil ? "Change its review" : "Add its review", onOk: .linkReviewClicked),
                       SheetAction(label: "Set the age yourself", onOk: .setAgeClicked)]
        if title.ownAge != nil { actions.append(SheetAction(label: "Use Common Sense's age", onOk: .clearAgeClicked)) }
        return TitleSheet(title: title.title, summary: summary, actions: actions)
    }

    private func lineOf(_ title: RatedTitle) -> TitleLine {
        let standing = switch title.state {
        case .rated: "Common Sense \(title.age.map { "\($0)+" } ?? "rated")"
        case .notFound: "Not found on Common Sense"
        case .notLookedUp: "Not looked up yet"
        }
        let detail = [title.year.map(String.init), title.isShow ? "Show" : "Movie", standing, title.ownAge.map { "Set by you: \($0)+" }]
        return TitleLine(itemId: title.itemId, title: title.title, detail: detail.compactMap { $0 }.joined(separator: " · "),
                         age: title.ownAge ?? (title.state == .rated ? title.age : nil), isOwnAge: title.ownAge != nil)
    }

    private func syncDetailOf(_ progress: SyncProgress, titles: [RatedTitle]) -> String {
        let rated = titles.filter { $0.state == .rated }.count
        let summary = "\(rated) of \(titles.count) rated"
        return switch progress {
        case .idle: "\(summary). Looks up every title not asked about yet"
        case .running(let found, let total):
            total == 0 ? "Getting your library ready…" : "Syncing in the background: \(found) of \(total) found so far"
        case .done(let found, let total): "\(summary). Last sync found \(found) of \(total)"
        case .failed(let reason): "Stopped: \(reason). OK to try again"
        }
    }
}
