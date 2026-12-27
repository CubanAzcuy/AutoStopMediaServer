import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The Material icons of the Kotlin app's title page (Apache 2.0), as their paths on a 24 square.

private let playData = "M8,5v14l11,-7z"
private let restartData = "M12,5V1L7,6l5,5V7c3.31,0 6,2.69 6,6s-2.69,6 -6,6 -6,-2.69 -6,-6H4c0,4.42 3.58,8 8,8s8,-3.58 8,-8 -3.58,-8 -8,-8z"
private let trailerData = "M18,4l2,4h-3l-2,-4h-2l2,4h-3l-2,-4H8l2,4H7L5,4H4c-1.1,0 -1.99,0.9 -1.99,2L2,18c0,1.1 0.9,2 2,2h16c1.1,0 2,-0.9 2,-2V4h-4z"
private let watchedData = "M12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM10,17l-5,-5 1.41,-1.41L10,14.17l7.59,-7.59L19,8l-9,9z"
private let unwatchedData = "M9,16.17L4.83,12l-1.42,1.41L9,19 21,7l-1.41,-1.41z"
private let favoriteData = "M12,21.35l-1.45,-1.32C5.4,15.36 2,12.28 2,8.5 2,5.42 4.42,3 7.5,3c1.74,0 3.41,0.81 4.5,2.09C13.09,3.81 14.76,3 16.5,3 19.58,3 22,5.42 22,8.5c0,3.78 -3.4,6.86 -8.55,11.54L12,21.35z"
private let favoriteBorderData = "M16.5,3c-1.74,0 -3.41,0.81 -4.5,2.09C10.91,3.81 9.24,3 7.5,3 4.42,3 2,5.42 2,8.5c0,3.78 3.4,6.86 8.55,11.54L12,21.35l1.45,-1.32C18.6,15.36 22,12.28 22,8.5 22,5.42 19.58,3 16.5,3zM12.1,18.55l-0.1,0.1 -0.1,-0.1C7.14,14.24 4,11.39 4,8.5 4,6.5 5.5,5 7.5,5c1.54,0 3.04,0.99 3.57,2.36h1.87C13.46,5.99 14.96,5 16.5,5c2,0 3.5,1.5 3.5,3.5 0,2.89 -3.14,5.74 -7.9,10.05z"
private let infoData = "M11,7h2v2h-2zM11,11h2v6h-2zM12,2C6.48,2 2,6.48 2,12s4.48,10 10,10 10,-4.48 10,-10S17.52,2 12,2zM12,20c-4.41,0 -8,-3.59 -8,-8s3.59,-8 8,-8 8,3.59 8,8 -3.59,8 -8,8z"
private let backData = "M20,11H7.83l5.59,-5.59L12,4l-8,8 8,8 1.41,-1.41L7.83,13H20v-2z"
private let viewport: CGFloat = 24
private let iconSize: CGFloat = 20

/// The icon of one button under the overview.
@Composable
func DetailsIcon(_ button: DetailsButton, color: Color) {
    let data = switch button.action {
    case .play: playData
    case .restart: restartData
    case .trailer: trailerData
    case .watched: button.on ? watchedData : unwatchedData
    case .favorite: button.on ? favoriteData : favoriteBorderData
    case .mediaInfo: infoData
    }
    PathIcon(data: data, color: color)
}

/// The phone's back arrow.
@Composable
func BackIcon(color: Color) {
    PathIcon(data: backData, color: color)
}

@Composable
private func PathIcon(data: String, color: Color) {
    let path = remember(data) { PathParser().parsePathString(data).toPath() }
    Canvas(Modifier.empty.size(iconSize)) { scope in
        scope.scale(scope.size.width / viewport, scope.size.height / viewport, pivot: .zero) {
            scope.drawPath(path, color: color)
        }
    }
}
