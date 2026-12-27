import SdkApi

/// One fact about a title, to show as a badge: its age rating, its resolution, or its HDR format. Plain data, so a presenter can make the
/// list (`badgesOf`) and the screen just draws it (`MediaBadgeRow`).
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
        if video.isHdr { badges.append(.hdr(video.range, dolbyVisionProfile: video.dolbyVision?.profile)) }
    }
    return badges
}
