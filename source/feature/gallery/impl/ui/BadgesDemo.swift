import CoreUI
import CoreUILogic
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let badgeHeights: [CGFloat] = [28, 56]
private let ageRatings = ["G", "PG", "PG-13", "R", "NC-17", "TV-MA"]
private let dolbyVisionProfiles = [5, 7, 8]
private let tallTape = [
    MediaBadge.ageRating("R"), MediaBadge.quality(.uhd4K),
    MediaBadge.hdr(.dolbyVision, dolbyVisionProfile: 8),
]
private let plainTape = [MediaBadge.ageRating("PG"), MediaBadge.quality(.hd720p)]
// swiftlint:disable:next large_tuple - a local grouping of values
private let tapes: [(title: String, badges: [MediaBadge], color: Int)] = [
    ("I Come in Peace", tallTape, 0x2BB3C9), ("The Last Horror Movie", tallTape, 0x221A1A),
    ("Robocop", tallTape, 0x1E3A8A),
    ("Hellraiser: Inferno", tallTape, 0x141414), ("Ghost World", plainTape, 0x3FB27F),
    ("Doug's 1st Movie", plainTape, 0xE8EEF2),
]

/// Every badge, at card size and large, to check they scale cleanly.
@Composable
func BadgesDemo(onBack: @escaping () -> Void) {
    DemoScreen(.badges, onBack: onBack, spacing: 28) { _ in
        for height in badgeHeights {
            key(height) { BadgeRows(height: height) }
        }
    }
}

@Composable
private func BadgeRows(height: CGFloat) {
    // The HDR badges are taller than the others: they have a caption line under the format.
    let hdr = height * 1.4
    Column(spacing: 12, horizontalAlignment: .center) {
        Readout("Height \(Int(height))")
        DemoRow(spacing: height * 0.4) {
            for resolution in Resolution.allCases {
                key(resolution) { ResolutionBadge(resolution, height: height) }
            }
        }
        DemoRow(spacing: height * 0.4) {
            for rating in ageRatings {
                key(rating) { AgeRatingBadge(rating, height: height) }
            }
        }
        DemoRow(spacing: height * 0.4) {
            DynamicRangeBadge(.hdr10, height: hdr)
            DynamicRangeBadge(.hdr10Plus, height: hdr)
            DynamicRangeBadge(.hlg, height: hdr)
            for profile in dolbyVisionProfiles {
                key(profile) {
                    DynamicRangeBadge(.dolbyVision, dolbyVisionProfile: profile, height: hdr)
                }
            }
        }
    }
}

/// A shelf of tapes, all one size, title text only (the gallery has no server: no art or pictures).
@Composable
func VhsSpinesDemo(onBack: @escaping () -> Void) {
    DemoScreen(.vhsSpines, onBack: onBack) { _ in
        // Standing on one shelf line, like the photo.
        DemoRow(spacing: 6, verticalAlignment: .bottom) {
            for tape in tapes {
                key(tape.title) {
                    VhsSpine(tape.title, look: SpineLook(color: tape.color, badges: tape.badges))
                }
            }
        }
    }
}
