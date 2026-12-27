import CoreUILogic
import SdkApi

// A title as the card the screens draw.

extension MediaItem {
    /// What's left of this to watch (all of it, when it's not started); nil when its length isn't known.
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
        let number = [seasonNumber.map { "S\($0)" }, episodeNumber.map { "E\($0)" }].compactMap { $0 }.joined(separator: " · ")
        return number.isEmpty ? nil : number
    }

    /// The facts as one line: "1992 · R · 2h 10m · 4K · Dolby Vision 7 · Western".
    var factsLine: String? {
        let video = bestVideo
        let genreNames = genres.prefix(2).joined(separator: ", ")
        let line = [year.map(String.init), officialRating, runtime.flatMap(hoursAndMinutes), video.flatMap { resolutionLabel($0.resolution) },
                    video.flatMap { $0.isHdr ? hdrLabel($0.range, profile: $0.dolbyVision?.profile) : nil },
                    genreNames.isEmpty ? nil : genreNames]
            .compactMap { $0 }.joined(separator: " · ")
        return line.isEmpty ? nil : line
    }

    /// How much of it has been watched, 0 to 1; nil: not started, or the length isn't known.
    var watchedPart: Double? {
        guard let position = userData.resumePosition, let runtime, position > .zero, runtime > .zero else { return nil }
        return min(position / runtime, 1)
    }
}

/// `item` as a card on a shelf, or in the spotlight.
public func shelfCardOf(_ item: MediaItem) -> ShelfCard {
    ShelfCard(id: item.id, title: item.name, subtitle: item.type == .episode ? item.episodeNumbers : item.year.map(String.init),
              posterUrl: item.artwork.tall, wideUrl: item.artwork.wide, backdropUrl: item.artwork.backdrop,
              stillUrl: item.type == .episode ? item.artwork.thumb : nil, facts: item.factsLine, overview: item.overview,
              progress: item.watchedPart, watched: item.userData.played, spine: spineLookOf(item))
}

/// `item`'s VHS spine.
private func spineLookOf(_ item: MediaItem) -> SpineLook {
    let category = item.genres.prefix(2).joined(separator: "/")
    return SpineLook(posterUrl: item.artwork.poster, logoUrl: item.artwork.logo, color: item.artwork.posterColor,
                     category: category.isEmpty ? nil : category, badges: badgesOf(item))
}

/// `item` as a tile of the grid look's Home: its title, what's left of it, whether it can play now.
public func gridCardOf(_ item: MediaItem, available: Bool) -> ShelfCard {
    var card = shelfCardOf(item)
    card.title = item.tileTitle
    card.length = item.lengthLeft.flatMap(hoursAndMinutes)
    card.available = available
    return card
}

private func hoursAndMinutes(_ length: Duration) -> String? {
    let minutes = length.components.seconds / 60
    if minutes <= 0 { return nil }
    return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
}

private func resolutionLabel(_ resolution: Resolution) -> String? {
    switch resolution {
    case .uhd4K: "4K"
    case .fhd1080p: "1080p"
    case .hd720p: "720p"
    case .sd: "SD"
    case .unknown: nil
    }
}

private func hdrLabel(_ range: DynamicRange, profile: Int?) -> String? {
    switch range {
    case .sdr: nil
    case .hdr10: "HDR10"
    case .hdr10Plus: "HDR10+"
    case .hlg: "HLG"
    case .dolbyVision: profile.map { "Dolby Vision \($0)" } ?? "Dolby Vision"
    }
}
