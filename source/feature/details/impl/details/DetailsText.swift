import CoreUILogic
import FeatureMainApi
import SdkApi

// What a title's page says, made from what's loaded: its header, buttons and shelves.

/// At most this many cast and crew (Jellyfin lists everyone).
private let maxPeople = 30

/// A face, three times its size on a TV.
private let faceSize = PictureSize(width: 240, height: 240)

/// The top of `item`'s page.
func itemInfoOf(_ item: MediaItem) -> MovieItemInfo {
    MovieItemInfo(
        title: item.name,
        backdropUrl: sizedPictureUrl(item.artwork.backdrop ?? item.artwork.wide, .backdrop),
        logoUrl: sizedPictureUrl(item.artwork.logo, .logo),
        posterUrl: sizedPictureUrl(item.artwork.tall, .poster),
        badges: badgesOf(item),
        facts: factsBesideBadgesOf(item),
        overview: notBlank(item.overview),
        tagline: notBlank(item.tagline),
    )
}

/// Play (or Resume), Restart (always: from the start, whatever the server remembers), Trailer,
/// Watched, Favourite, Media info; the ones that apply. A show: Play its first episode, no Restart
/// or Media info (the episodes have the files).
func buttonsOf(_ page: DetailsPage, favoritesSupported: Bool) -> [DetailsButton] {
    let item = page.item
    let series = item.type == .series
    let first = page.firstEpisode
    let resume = series ? first?.userData.resumePosition : item.userData.resumePosition
    // Not until the extras are in: one on the server goes before a linked one.
    let hasTrailer =
        !page.pending.contains(.extras)
        && (page.extras.contains { $0.kind == .trailer } || !item.remoteTrailers.isEmpty)
    let playLabel = if series, let first { "Play \(episodeLabel(first) ?? "")" } else { "Play" }
    var buttons: [DetailsButton] = []
    if let resume {
        buttons.append(DetailsButton(.play, "Resume from \(clock(resume))"))
        // A show's Play is there while its episodes load, so that it keeps its place and the focus;
        // it does nothing until they have.
    } else if !series || first != nil || page.pending.contains(.episodes) {
        buttons.append(DetailsButton(.play, playLabel))
    }
    if !series { buttons.append(DetailsButton(.restart, "Restart")) }
    if hasTrailer { buttons.append(DetailsButton(.trailer, "Trailer")) }
    buttons.append(
        DetailsButton(
            .watched,
            item.userData.played ? "Watched" : "Mark watched",
            on: item.userData.played,
        )
    )
    if favoritesSupported { buttons.append(favoriteButton(item)) }
    if !series { buttons.append(DetailsButton(.mediaInfo, "Media info")) }
    return buttons
}

func favoriteButton(_ item: MediaItem) -> DetailsButton {
    DetailsButton(
        .favorite,
        item.userData.isFavorite ? "Favourite" : "Add to favourites",
        on: item.userData.isFavorite,
    )
}

/// The shelves under the buttons. A show's episodes come first.
func shelvesOf(_ page: DetailsPage) -> [DetailsShelfRow] {
    if page.pending.contains(.episodes) { return [] }
    let similar = page.similar.map(shelfCardOf).oncePerTitle()
    return [
        row(.episodes, episodeCards(page), ShelfContent.stills),
        row(.castAndCrew, personCards(page.item), ShelfContent.people),
        row(.chapters, chapterCards(page.item), ShelfContent.stills),
        row(.extras, extraCards(page), ShelfContent.stills),
        row(.moreLikeThis, similar, ShelfContent.titles),
    ]
    .compactMap { $0 }
}

/// A shelf of `cards`; nil when there are none.
private func row<Card>(
    _ shelf: DetailsShelf,
    _ cards: [Card],
    _ content: ([Card]) -> ShelfContent,
) -> DetailsShelfRow? {
    cards.isEmpty ? nil : DetailsShelfRow(shelf: shelf, content: content(cards))
}

private func episodeCards(_ page: DetailsPage) -> [StillCardItem] {
    page.episodes
        .map { episode in
            StillCardItem(
                id: episode.id,
                title: episode.name,
                subtitle: [episodeLabel(episode), episode.runtime.flatMap(hoursAndMinutes)]
                    .compactMap { $0 }.joined(separator: " · "),
                imageUrl: sizedPictureUrl(episode.artwork.thumb ?? episode.artwork.wide, .wide),
            )
        }
        .oncePerTitle()
}

private func personCards(_ item: MediaItem) -> [PersonCardItem] {
    item.people.prefix(maxPeople)
        .map { person in
            PersonCardItem(
                id: "\(person.id)-\(person.kind)-\(person.role ?? "")",
                name: person.name,
                role: notBlank(person.role) ?? label(person.kind),
                imageUrl: sizedPictureUrl(person.imageUrl, faceSize),
            )
        }
        .oncePerTitle()
}

private func chapterCards(_ item: MediaItem) -> [StillCardItem] {
    item.chapters.enumerated()
        .map { index, chapter in
            StillCardItem(
                id: "chapter-\(index)",
                title: notBlank(chapter.name) ?? "Chapter \(index + 1)",
                subtitle: clock(chapter.start),
                imageUrl: sizedPictureUrl(chapter.imageUrl, .wide),
            )
        }
}

private func extraCards(_ page: DetailsPage) -> [StillCardItem] {
    page.extras
        .map { extra in
            StillCardItem(
                id: extra.id,
                title: extra.name,
                subtitle: [
                    label(extra.kind), extra.runtime.flatMap { $0 > .zero ? clock($0) : nil },
                ]
                .compactMap { $0 }.joined(separator: " · "),
                // Its own frame (a screenshot); the movie's backdrop if it has none.
                imageUrl: sizedPictureUrl(extra.artwork.thumb ?? extra.artwork.wide, .wide),
            )
        }
        .oncePerTitle()
}

/// "S1 · E3", or "Special" for season 0; nil when the server didn't number it.
private func episodeLabel(_ item: MediaItem) -> String? {
    if item.seasonNumber == 0 { return "Special" }
    if let season = item.seasonNumber, let number = item.episodeNumber {
        return "S\(season) · E\(number)"
    }
    return item.episodeNumber.map { "E\($0)" }
}

private func notBlank(_ text: String?) -> String? {
    guard let text, !text.allSatisfy(\.isWhitespace) else { return nil }
    return text
}

private func label(_ kind: PersonKind) -> String? {
    switch kind {
        case .actor: nil
        case .director: "Director"
        case .writer: "Writer"
        case .producer: "Producer"
        case .other: nil
    }
}

private func label(_ kind: ExtraKind) -> String {
    switch kind {
        case .trailer: "Trailer"
        case .behindTheScenes: "Behind the scenes"
        case .featurette: "Featurette"
        case .deletedScene: "Deleted scene"
        case .interview: "Interview"
        case .scene: "Scene"
        case .short: "Short"
        case .clip: "Clip"
        case .other: "Extra"
    }
}
