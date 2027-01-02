// swiftlint:disable line_length - SVG path data, kept as one string each
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The servers' marks, as the Kotlin app's `ic_jellyfin.xml` and `ic_plex.xml` draw them.
//
// The Jellyfin mark is part of the Jellyfin project (https://jellyfin.media), all copyright the
// Jellyfin contributors, licensed under CC BY-SA 4.0
// (http://creativecommons.org/licenses/by-sa/4.0/). The Plex chevron identifies the Plex server
// option; Plex and its logo are trademarks of Plex, Inc.

private let jellyfinViewport = CGSize(width: 512, height: 512)
private let jellyfinInner =
    "M256,201.6c-20.4,0 -86.2,119.3 -76.2,139.4s142.5,19.9 152.4,0S276.5,201.6 256,201.6z"
private let jellyfinOuter =
    "M256,23.3c-61.6,0 -259.8,359.4 -229.6,420.1s429.3,60 459.2,0S317.6,23.3 256,23.3zM406.5,390.8c-19.6,39.3 -281.1,39.8 -300.9,0s110.1,-275.3 150.4,-275.3S426.1,351.4 406.5,390.8z"
private let jellyfinColors = [Color(0xFFAA_5CC3), Color(0xFF00_A4DC)]
private let jellyfinStart = CGPoint(x: 110.25, y: 213.3)
private let jellyfinEnd = CGPoint(x: 496.14, y: 436.09)

private let plexViewport = CGSize(width: 267, height: 439)
private let plexChevron = "M0,0 L127,0 L267,219.5 L127,439 L0,439 L140,219.5 Z"
/// Bright yellow at the bend, deepening to orange at the ends.
private let plexColors = [Color(0xFFF6_BE17), Color(0xFFCC_7A26)]
private let plexCenter = CGPoint(x: 140, y: 219.5)
private let plexRadius: CGFloat = 230

/// The Jellyfin mark, fitted in a square of `size`.
@Composable
public func JellyfinLogo(
    size: CGFloat,
    modifier: Modifier = .empty,
    contentDescription: String? = nil,
) {
    let paths = remember { [logoPath(jellyfinInner), logoPath(jellyfinOuter)] }
    Canvas(logoModifier(modifier, size, contentDescription)) { scope in
        let fit = min(
            scope.size.width / jellyfinViewport.width,
            scope.size.height / jellyfinViewport.height,
        )
        let brush = Brush.linearGradient(jellyfinColors, start: jellyfinStart, end: jellyfinEnd)
        scope.translate(
            left: (scope.size.width - jellyfinViewport.width * fit) / 2,
            top: (scope.size.height - jellyfinViewport.height * fit) / 2,
        ) {
            scope.scale(fit, fit, pivot: .zero) {
                for path in paths { scope.drawPath(path, brush: brush) }
            }
        }
    }
}

/// The Plex chevron, fitted in a square of `size`.
@Composable
public func PlexLogo(size: CGFloat, modifier: Modifier = .empty, contentDescription: String? = nil)
{
    let path = remember { logoPath(plexChevron) }
    Canvas(logoModifier(modifier, size, contentDescription)) { scope in
        let fit = min(
            scope.size.width / plexViewport.width,
            scope.size.height / plexViewport.height,
        )
        let brush = Brush.radialGradient(plexColors, center: plexCenter, radius: plexRadius)
        scope.translate(
            left: (scope.size.width - plexViewport.width * fit) / 2,
            top: (scope.size.height - plexViewport.height * fit) / 2,
        ) {
            scope.scale(fit, fit, pivot: .zero) {
                scope.drawPath(path, brush: brush)
            }
        }
    }
}

private func logoModifier(_ modifier: Modifier = .empty, _ size: CGFloat, _ words: String?)
    -> Modifier
{
    modifier.size(size).semantics { if let words { $0.contentDescription = words } }
}

private func logoPath(_ data: String) -> Path {
    PathParser().parsePathString(data).toPath()
}
