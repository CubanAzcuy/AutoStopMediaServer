import CoreNavigation
import CorePresenter
import CoreStorageApi
import CoreUILogic
import DataLibraryApi
import FeatureDetailsApi
import FeatureMainApi
import FeaturePlayerApi
import IntegrationsCommonSenseApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

/// The sheet open over the page. Common Sense: its breakdown, or without a review yet, linking its
/// page.
enum DetailsOpenSheet: Equatable { case overview, mediaInfo, commonSense }

/// What the page keeps.
struct DetailsKept: Equatable {
    var page: DetailsPage?
    var error: String?
    var notice: String?
    /// Turns false if the server says it has none (Plex).
    var favoritesSupported = true
    var sheet: DetailsOpenSheet?
    /// The address being typed to link its page by hand (nil: not started, use the guess).
    var linkAddress: String?
    var linkNotice: String?

    mutating func changeUserData(_ change: (inout UserData) -> Void) {
        guard var page else { return }
        change(&page.item.userData)
        self.page = page
    }
}

/// The last shelves made and the page they were made from: a long show's episodes are not mapped
/// again for every sheet or rating. Used on the main thread.
final class DetailsMadeShelves {
    private var page: DetailsPage?
    private var made: [DetailsShelfRow] = []

    func shelves(of page: DetailsPage) -> [DetailsShelfRow] {
        if self.page != page {
            self.page = page
            made = shelvesOf(page)
        }
        return made
    }
}

/// One load of the page: of whose session, which title, and the how-many-th try.
struct DetailsLoad: Hashable {
    var session: ObjectIdentifier
    var itemId: String
    var attempt: Int
}

/// Something to play: the `player` for it, how long it has to go (`length`; nil: unknown), and
/// where the title stopped before (`resume`; nil: nowhere to go back from).
struct DetailsStart {
    var player: TitlePlayer
    var length: Duration?
    var resume: Duration?
}

extension DetailsKept {
    /// What's kept after an `event` that only changes the sheet. The others change nothing here.
    func after(_ event: MovieDetailsEvent, canShowCommonSense: Bool) -> DetailsKept {
        var next = self
        switch event {
            case .overviewClicked: next.sheet = .overview
            case .commonSenseClicked:
                if canShowCommonSense {
                    next.sheet = .commonSense
                    next.linkNotice = nil
                }
            case .sheetClosed: next.sheet = nil
            case .linkAddressChanged(let address):
                next.linkAddress = address
                next.linkNotice = nil
            case .itemClicked, .buttonClicked, .optionPicked, .cardClicked, .linkLookUpClicked,
                .timeUpOk, .retryClicked, .backClicked:
                break
        }
        return next
    }

    /// The sheet as the screen shows it.
    func openSheet(shown: DetailsPage, review: CommonSenseReview?, canLinkReview: Bool)
        -> DetailsSheet?
    {
        switch sheet {
            case nil: nil
            case .overview: .overview
            case .mediaInfo: .mediaInfo
            case .commonSense:
                if let review {
                    .commonSense(review)
                } else if canLinkReview {
                    .linkPage(address: linkAddress ?? shown.guessedPage, notice: linkNotice)
                } else {
                    nil
                }
        }
    }
}

extension DetailsStart {
    /// An episode, a trailer or an extra, with the server's default tracks, at `from`.
    init(id: String, from: Duration? = nil, length: Duration?, resume: Duration? = nil) {
        self.init(
            player: TitlePlayer(itemId: id, startMs: from?.milliseconds ?? 0, fromDetails: true),
            length: length,
            resume: resume,
        )
    }

    /// A trailer or another bonus video.
    init(extra: Extra) {
        self.init(id: extra.id, length: extra.runtime.flatMap { $0 > .zero ? $0 : nil })
    }

    /// `item` with the picked version, audio and subtitles, at `from` (nil: the start).
    init(_ item: MediaItem, picks: Picks, from: Duration?, resume: Duration?) {
        let player = TitlePlayer(
            itemId: item.id,
            startMs: from?.milliseconds ?? 0,
            versionId: picks.versionId,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
            fromDetails: true,
        )
        self.init(player: player, length: item.lengthFrom(from), resume: resume)
    }
}

extension DetailsPage {
    /// The likeliest review page, to start the address from.
    var guessedPage: String { commonSenseReviewUrl(item.name, show: item.type == .series) }

    /// The page's title: from the resume point unless `fromStart`. A show plays its first episode
    /// (not a special).
    func start(_ picks: Picks, fromStart: Bool) -> DetailsStart? {
        if item.type != .series {
            let from = fromStart ? nil : item.userData.resumePosition
            return DetailsStart(
                item,
                picks: picks,
                from: from,
                resume: item.userData.resumePosition,
            )
        }
        guard let first = firstEpisode else { return nil }
        let from = fromStart ? nil : first.userData.resumePosition
        return DetailsStart(
            id: first.id,
            from: from,
            length: first.lengthFrom(from),
            resume: first.userData.resumePosition,
        )
    }

    /// What a card plays, or nil if it doesn't play.
    func start(_ shelf: DetailsShelf, index: Int, id: String, picks: Picks) -> DetailsStart? {
        switch shelf {
            case .episodes:
                return episodes.first { $0.id == id }
                    .map { episode in
                        DetailsStart(
                            id: episode.id,
                            from: episode.userData.resumePosition,
                            length: episode.lengthFrom(episode.userData.resumePosition),
                        )
                    }
            case .chapters:
                guard item.chapters.indices.contains(index) else { return nil }
                let chapter = item.chapters[index]
                return DetailsStart(
                    item,
                    picks: picks,
                    from: chapter.start,
                    resume: item.userData.resumePosition,
                )
            case .extras: return extras.first { $0.id == id }.map { DetailsStart(extra: $0) }
            // No person screen yet.
            case .castAndCrew: return nil
            case .moreLikeThis: return nil  // itemClicked
        }
    }
}
