import CoreUILogic
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// Badges for a title's video and rating, drawn in code (no image files): sharp at any size, 4K
// screens included. Each takes a `height` and scales everything from it: frame, padding, text.

/// The dark plate inside a resolution badge's frame.
private let plate = Color(0x1F / 255.0, 0x25 / 255.0, 0x26 / 255.0)

/// The grey strip under an HDR badge's rainbow.
private let captionGrey = Color(0xD6 / 255.0, 0xD6 / 255.0, 0xD6 / 255.0)

/// The spectrum strip on an HDR badge, left to right.
private let rainbow = Brush.horizontalGradient(
    [0xD9418C, 0x4B3A8F, 0x2F5DA8, 0x49A6D9, 0x5FAE57, 0xF2E35A, 0xEE9B3E, 0xD9452F].map(rgb)
)

private let black = Color(0, 0, 0)
private let white = Color(1, 1, 1)

/// The metals for `ResolutionBadge`: a top-to-bottom sheen, used for both the frame and the label.
private let gold = Brush.verticalGradient([rgb(0xFBE58A), rgb(0xEBC255), rgb(0xD38D2E)])
private let silver = Brush.verticalGradient([rgb(0xF6F7F8), rgb(0xC9CED3), rgb(0x8F969D)])
private let whiteMetal = Brush.verticalGradient([rgb(0xFFFFFF), rgb(0xEDEDED), rgb(0xD2D2D2)])

/// 0xRRGGBB, opaque.
func rgb(_ value: Int) -> Color {
    Color(
        Float((value >> 16) & 0xFF) / 255,
        Float((value >> 8) & 0xFF) / 255,
        Float(value & 0xFF) / 255,
    )
}

/// The video's resolution as a framed badge: a metal frame around a dark plate, the label in the
/// same metal. 4K and 1080p are gold ("4K", "HD"), 720p silver ("HD"), SD white ("SD"). Nothing
/// for `.unknown`.
@Composable
public func ResolutionBadge(
    _ resolution: Resolution,
    modifier: Modifier = .empty,
    height: CGFloat = 28,
) {
    if resolution != .unknown {
        let label = resolution == .uhd4K ? "4K" : resolution == .sd ? "SD" : "HD"
        let metal = resolution == .hd720p ? silver : resolution == .sd ? whiteMetal : gold
        let size = LocalDensity.current.toSp(height * 0.58)
        Box(
            modifier
                .height(height)
                .background(metal, shape: .rounded(height * 0.06))
                .padding(height * 0.1)
                .background(plate),
            contentAlignment: .center,
        ) {
            BasicText(
                label,
                modifier: Modifier.empty.padding(horizontal: height * 0.32),
                style: badgeText(size, .ExtraBold, .SansSerif).merge(TextStyle(brush: metal)),
                softWrap: false,
                maxLines: 1,
            )
        }
    }
}

/// The age rating as a sticker: white, a black inner border, bold black serif letters ("PG-13",
/// "R", "TV-MA"). Shows whatever the server sends, so it works for any country's ratings.
@Composable
public func AgeRatingBadge(_ rating: String, modifier: Modifier = .empty, height: CGFloat = 28) {
    let size = LocalDensity.current.toSp(height * 0.56)
    Box(
        modifier
            .height(height)
            .background(white, shape: .rounded(height * 0.12))
            .padding(height * 0.1)
            .border(height * 0.06, black),
        contentAlignment: .center,
    ) {
        BasicText(
            rating,
            modifier: Modifier.empty.padding(horizontal: height * 0.22),
            style: badgeText(size, .Black, .Serif, color: black),
            softWrap: false,
            maxLines: 1,
        )
    }
}

/// The video's HDR format: the format big and white on black, a rainbow strip, and its name small
/// on grey below. HDR10 shows "HDR", HDR10+ "HDR10+", HLG "HLG", Dolby Vision "DV" and its profile
/// ("DV 8"). Nothing for SDR. `showCaption`: the name line; off by default below 32, where it would
/// be too small to read (then it's the format and the strip, the same height as the other badges).
@Composable
public func DynamicRangeBadge(
    _ range: DynamicRange,
    modifier: Modifier = .empty,
    dolbyVisionProfile: Int? = nil,
    height: CGFloat = 28,
    showCaption: Bool? = nil,
) {
    if range != .sdr {
        let caption = showCaption ?? (height >= 32)
        let density = LocalDensity.current
        let labelSize = density.toSp(height * (caption ? 0.48 : 0.6))
        Column(
            modifier
                .height(height)
                .width(.max)
                .background(white, shape: .rounded(height * 0.1))
                .padding(height * 0.05)
        ) {
            Box(
                Modifier.empty.weight(caption ? 0.7 : 0.9).fillMaxWidth().background(black),
                contentAlignment: .center,
            ) {
                BasicText(
                    hdrBadgeLabel(range, profile: dolbyVisionProfile),
                    modifier: Modifier.empty.padding(horizontal: height * 0.18),
                    style: badgeText(labelSize, .Bold, .SansSerif, color: white),
                    softWrap: false,
                    maxLines: 1,
                )
            }
            Box(
                Modifier.empty.height(height * (caption ? 0.05 : 0.1)).fillMaxWidth()
                    .background(rainbow)
            ) {}
            if caption {
                RangeCaption(range, height: height, modifier: Modifier.empty.weight(0.25))
            }
        }
    }
}

/// The grey strip under the rainbow, on a badge big enough to read it.
@Composable
private func RangeCaption(
    _ range: DynamicRange,
    height: CGFloat,
    modifier: Modifier = .empty,
) {
    let captionSize = LocalDensity.current.toSp(height * 0.13)
    Box(
        modifier.fillMaxWidth().background(captionGrey),
        contentAlignment: .center,
    ) {
        BasicText(
            hdrBadgeCaption(range),
            modifier: Modifier.empty.padding(horizontal: height * 0.12),
            style: badgeText(captionSize, .Normal, .SansSerif, color: black)
                .copy(letterSpacing: .em(0.18)),
            softWrap: false,
            maxLines: 1,
        )
    }
}

/// A video's badges in a row: its resolution, then its HDR format (if any). E.g. on a details
/// screen: `VideoBadges(version.video)`.
@Composable
public func VideoBadges(_ video: VideoTrack, modifier: Modifier = .empty, height: CGFloat = 28) {
    Row(modifier, horizontalArrangement: .spacedBy(height * 0.3), verticalAlignment: .center) {
        ResolutionBadge(video.resolution, height: height)
        DynamicRangeBadge(
            video.range,
            dolbyVisionProfile: video.dolbyVision?.profile,
            height: height,
        )
    }
}

/// `badges` in a row, each drawn by its badge composable, all `height` tall.
@Composable
public func MediaBadgeRow(
    _ badges: [MediaBadge],
    modifier: Modifier = .empty,
    height: CGFloat = 18,
) {
    Row(modifier, horizontalArrangement: .spacedBy(height * 0.3), verticalAlignment: .center) {
        for badge in badges {
            key(badge) { MediaBadgeView(badge, height: height) }
        }
    }
}

/// One badge, by its kind.
@Composable
func MediaBadgeView(_ badge: MediaBadge, height: CGFloat, modifier: Modifier = .empty) {
    switch badge {
        case .ageRating(let rating): AgeRatingBadge(rating, modifier: modifier, height: height)
        case .quality(let resolution):
            ResolutionBadge(resolution, modifier: modifier, height: height)
        case .hdr(let range, let profile):
            DynamicRangeBadge(
                range,
                modifier: modifier,
                dolbyVisionProfile: profile,
                height: height,
            )
    }
}

private func hdrBadgeLabel(_ range: DynamicRange, profile: Int?) -> String {
    switch range {
        case .sdr: ""
        case .hdr10: "HDR"
        case .hdr10Plus: "HDR10+"
        case .hlg: "HLG"
        case .dolbyVision: profile.map { "DV \($0)" } ?? "DV"
    }
}

private func hdrBadgeCaption(_ range: DynamicRange) -> String {
    switch range {
        case .sdr: ""
        case .hdr10, .hdr10Plus: "High Dynamic Range"
        case .hlg: "Hybrid Log-Gamma"
        case .dolbyVision: "Dolby Vision"
    }
}

/// Badge text: one tight line, centred on its box (no font padding above or below). `size` ignores
/// the user's font scale: badges are artwork, sized by their height.
private func badgeText(
    _ size: TextUnit,
    _ weight: FontWeight,
    _ family: FontFamily,
    color: Color? = nil,
) -> TextStyle {
    TextStyle(
        color: color,
        fontSize: size,
        fontWeight: weight,
        fontFamily: family,
        lineHeight: size,
        lineHeightStyle: LineHeightStyle(alignment: .center, trim: .both),
        platformStyle: PlatformTextStyle(includeFontPadding: false),
    )
}
