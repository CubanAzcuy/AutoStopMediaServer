import SdkApi

/// One fact about a title, to show as a badge: its age rating, its resolution, or its HDR format.
/// Plain data, so a presenter can make the list (`badgesOf`) and the screen just draws it
/// (`MediaBadgeRow`).
public enum MediaBadge: Hashable, Sendable {
    case ageRating(String)
    case quality(Resolution)
    case hdr(DynamicRange, dolbyVisionProfile: Int? = nil)
}

/// The badges for `item`: rating, then its best video's resolution and HDR format (if any).
public func badgesOf(_ item: MediaItem) -> [MediaBadge] {
    var badges: [MediaBadge] = []
    if let rating = item.officialRating { badges.append(.ageRating(rating)) }
    if let video = item.bestVideo {
        if video.resolution != .unknown { badges.append(.quality(video.resolution)) }
        if video.isHdr {
            badges.append(.hdr(video.range, dolbyVisionProfile: video.dolbyVision?.profile))
        }
    }
    return badges
}

/// The same facts as one line of text: "1992 · R · 2h 10m · 4K · Dolby Vision 7 · Western". Year,
/// rating, runtime, resolution, HDR format, up to two genres; anything missing is left out.
public func factsLineOf(_ item: MediaItem) -> String {
    let video = item.bestVideo
    return joinedFacts([
        item.year.map(String.init), item.officialRating, item.runtime.flatMap(hoursAndMinutes),
        video.flatMap { resolutionLabel($0.resolution) },
        video.flatMap { $0.isHdr ? hdrLabel($0.range, profile: $0.dolbyVision?.profile) : nil },
        genresOf(item),
    ])
}

/// The part of `factsLineOf` the badges don't show: year · runtime · genres. To sit beside them.
public func factsBesideBadgesOf(_ item: MediaItem) -> String {
    joinedFacts([item.year.map(String.init), item.runtime.flatMap(hoursAndMinutes), genresOf(item)])
}

private func joinedFacts(_ facts: [String?]) -> String {
    facts.compactMap { $0 }.joined(separator: " · ")
}

private func genresOf(_ item: MediaItem) -> String? {
    item.genres.isEmpty ? nil : item.genres.prefix(2).joined(separator: ", ")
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
