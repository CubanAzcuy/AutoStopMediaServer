import CoreUILogic

/// One episode as a show's page lists it, with its place in that list: the presenter is told the
/// place when the episode is played.
public struct EpisodeRow: Hashable, Sendable {
    public var place: Int
    public var still: StillCardItem

    public init(place: Int, still: StillCardItem) {
        self.place = place
        self.still = still
    }
}

/// The episodes on a show's page, in its order; none for a film, or while the page loads.
public func episodesOf(_ state: MovieDetailsState) -> [EpisodeRow] {
    guard let row = state.shelves.first(where: { $0.shelf == .episodes }),
        case .stills(let stills) = row.content
    else { return [] }
    return stills.enumerated().map { EpisodeRow(place: $0.offset, still: $0.element) }
}

/// Those of `episodes` with `words` in the title or the numbers ("S1 · E2"), whatever the case; all
/// of them for no words. Each keeps its place on the page.
public func episodes(_ episodes: [EpisodeRow], matching words: String) -> [EpisodeRow] {
    let wanted = words.lowercased()
    if wanted.isEmpty { return episodes }
    return episodes.filter {
        ($0.still.title + " " + ($0.still.subtitle ?? "")).lowercased().contains(wanted)
    }
}
