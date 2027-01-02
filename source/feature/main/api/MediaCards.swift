import CoreUILogic
import SdkApi

// A title as the card the screens draw.

extension MediaItem {
    /// What's left of this to watch (all of it, when it's not started); nil when its length isn't
    /// known.
    public var lengthLeft: Duration? {
        runtime.map { length in max(length - (userData.resumePosition ?? .zero), .zero) }
    }

    /// A movie's title; an episode's "S1 · E3 · Its title".
    var tileTitle: String {
        guard type == .episode, let number = episodeNumbers else { return name }
        return "\(number) · \(name)"
    }

    /// "S1 · E3"; nil when the server says neither.
    var episodeNumbers: String? {
        let number = [seasonNumber.map { "S\($0)" }, episodeNumber.map { "E\($0)" }]
            .compactMap { $0 }.joined(separator: " · ")
        return number.isEmpty ? nil : number
    }

    /// How much of it has been watched, 0 to 1; nil: not started, or the length isn't known.
    var watchedPart: Double? {
        guard let position = userData.resumePosition, let runtime, position > .zero, runtime > .zero
        else { return nil }
        return min(position / runtime, 1)
    }
}

/// `item` as a card on a shelf, or in the spotlight. Its pictures are asked for no larger than they
/// are shown.
public func shelfCardOf(_ item: MediaItem) -> ShelfCard {
    let facts = factsBesideBadgesOf(item)
    return ShelfCard(
        id: item.id,
        title: item.name,
        subtitle: item.type == .episode ? item.episodeNumbers : item.year.map(String.init),
        posterUrl: sizedPictureUrl(item.artwork.tall, .poster),
        wideUrl: sizedPictureUrl(item.artwork.wide, .wide),
        backdropUrl: sizedPictureUrl(item.artwork.backdrop, .backdrop),
        stillUrl: item.type == .episode ? sizedPictureUrl(item.artwork.thumb, .wide) : nil,
        facts: facts.isEmpty ? nil : facts,
        overview: item.overview ?? item.tagline,
        progress: item.watchedPart,
        watched: item.userData.played,
        spine: spineLookOf(item),
        badges: badgesOf(item),
    )
}

/// `item`'s VHS spine.
private func spineLookOf(_ item: MediaItem) -> SpineLook {
    let category = item.genres.prefix(2).joined(separator: "/")
    return SpineLook(
        posterUrl: sizedPictureUrl(item.artwork.poster, .poster),
        logoUrl: sizedPictureUrl(item.artwork.logo, .logo),
        color: item.artwork.posterColor,
        category: category.isEmpty ? nil : category,
        badges: badgesOf(item),
    )
}

/// `item` as a tile of the grid look's Home: its title, what's left of it, whether it can play now.
public func gridCardOf(_ item: MediaItem, available: Bool) -> ShelfCard {
    var card = shelfCardOf(item)
    card.title = item.tileTitle
    card.length = item.lengthLeft.flatMap(hoursAndMinutes)
    card.available = available
    return card
}
