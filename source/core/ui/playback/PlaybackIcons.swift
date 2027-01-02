// swiftlint:disable line_length - SVG path data, kept as one string each
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The Material icons of the playback chips (Apache 2.0), as their paths on a 24 square.

private let videoData =
    "M17,10.5V7c0,-0.55 -0.45,-1 -1,-1H4c-0.55,0 -1,0.45 -1,1v10c0,0.55 0.45,1 1,1h12c0.55,0 1,-0.45 1,-1v-3.5l4,4v-11l-4,4z"
private let audioData =
    "M3,9v6h4l5,5V4L7,9H3zM16.5,12c0,-1.77 -1.02,-3.29 -2.5,-4.03v8.05c1.48,-0.73 2.5,-2.25 2.5,-4.02zM14,3.23v2.06c2.89,0.86 5,3.54 5,6.71s-2.11,5.85 -5,6.71v2.06c4.01,-0.91 7,-4.49 7,-8.77s-2.99,-7.86 -7,-8.77z"
private let subtitlesData =
    "M20,4H4c-1.1,0 -2,0.9 -2,2v12c0,1.1 0.9,2 2,2h16c1.1,0 2,-0.9 2,-2V6c0,-1.1 -0.9,-2 -2,-2zM20,18H4V6h16v12zM6,10h2v2H6zM6,14h8v2H6zM16,14h2v2h-2zM10,10h8v2h-8z"
private let viewport: CGFloat = 24

/// The icon of one playback setting.
@Composable
func PlaybackIcon(_ setting: PlaybackSetting, size: CGFloat, color: Color) {
    let data =
        switch setting {
            case .version: videoData
            case .audio: audioData
            case .subtitles: subtitlesData
        }
    let path = remember(data) { PathParser().parsePathString(data).toPath() }
    Canvas(Modifier.empty.size(size)) { scope in
        scope.scale(scope.size.width / viewport, scope.size.height / viewport, pivot: .zero) {
            scope.drawPath(path, color: color)
        }
    }
}
