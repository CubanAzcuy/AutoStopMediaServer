import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// Icons drawn in code, so no icon library is needed. Each is its own composable, sized
// `glassIconSize` unless the caller's modifier sets a size, and coloured for text on glass by
// default.

public let glassIconSize: CGFloat = 16

private let iconStroke: CGFloat = 2

/// The named icons, for picking one by value. `Glyph` draws it.
public enum CircleIcon: Equatable, Sendable {
    case menu, previous, playPause, next, search, mic, settings, home, movies, shows, person
}

/// Draws an icon at a size. `playPause` draws play; use `PlayPauseIcon` directly to morph it.
@Composable
// A table: one line for each icon.
// swiftlint:disable:next cyclomatic_complexity
public func Glyph(
    _ icon: CircleIcon,
    size: CGFloat = glassIconSize,
    color: Color? = nil,
    modifier: Modifier = .empty,
) {
    let sized = modifier.size(size)
    switch icon {
        case .menu: MenuIcon(modifier: sized, color: color)
        case .previous: SkipIcon(forward: false, modifier: sized, color: color)
        case .playPause: PlayPauseIcon(morph: { 0 }, modifier: sized, color: color)
        case .next: SkipIcon(forward: true, modifier: sized, color: color)
        case .search: SearchIcon(modifier: sized, color: color)
        case .mic: MicIcon(modifier: sized, color: color)
        case .settings: GearIcon(modifier: sized, color: color)
        case .home: HomeIcon(modifier: sized, color: color)
        case .movies: MoviesIcon(modifier: sized, color: color)
        case .shows: ShowsIcon(modifier: sized, color: color)
        case .person: PersonIcon(modifier: sized, color: color)
    }
}

/// Three horizontal lines.
@Composable
public func MenuIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        for fraction in [0.25, 0.5, 0.75] as [CGFloat] {
            scope.drawLine(
                ink,
                start: CGPoint(x: 0, y: scope.size.height * fraction),
                end: CGPoint(x: scope.size.width, y: scope.size.height * fraction),
                strokeWidth: iconStroke,
                cap: .round,
            )
        }
    }
}

/// Skip arrow: a triangle pointing at a bar. Next and Previous are the same drawing; Previous is
/// Next mirrored left-to-right.
@Composable
public func SkipIcon(forward: Bool, modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        // Drawn as "next": triangle from 5% to 75% of the width pointing right, bar at 90%.
        let arrow = triangle(left: width * 0.05, right: width * 0.75, height: height)
        scope.scale(forward ? 1 : -1, 1) {
            scope.drawPath(arrow, color: ink)
            scope.drawLine(
                ink,
                start: CGPoint(x: width * 0.9, y: 0),
                end: CGPoint(x: width * 0.9, y: height),
                strokeWidth: iconStroke,
                cap: .round,
            )
        }
    }
}

/// Play that morphs into pause. `morph` 0 = play, 1 = pause; it is read only while drawing, so an
/// animation redraws the icon without recomposing anything.
///
/// Both states are two four-point shapes. As play, the first is a triangle (two points share the
/// tip) and the second is collapsed onto the tip. As pause, they are the two bars. Each point
/// slides in a straight line between the two, so the shapes blend instead of popping.
@Composable
public func PlayPauseIcon(
    morph: @escaping () -> CGFloat,
    modifier: Modifier = .empty,
    color: Color? = nil,
) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let progress = min(max(morph(), 0), 1)
        scope.drawPath(
            morphQuad(from: playFirst, to: pauseFirst, progress: progress, size: scope.size),
            color: ink,
        )
        scope.drawPath(
            morphQuad(from: playSecond, to: pauseSecond, progress: progress, size: scope.size),
            color: ink,
        )
    }
}

// The four corners (x, y as fractions of the icon) of each shape, as play and as pause. The play
// tip (0.88, 0.5) is optically centred: the triangle's visual centre sits on the icon's centre.
private let playFirst: [CGFloat] = [0.18, 0, 0.88, 0.5, 0.88, 0.5, 0.18, 1]
private let pauseFirst: [CGFloat] = [0.2, 0, 0.44, 0, 0.44, 1, 0.2, 1]
private let playSecond: [CGFloat] = [0.88, 0.5, 0.88, 0.5, 0.88, 0.5, 0.88, 0.5]
private let pauseSecond: [CGFloat] = [0.56, 0, 0.8, 0, 0.8, 1, 0.56, 1]

/// The four-point shape `progress` of the way from `from` to `to`, scaled to `size`.
private func morphQuad(from: [CGFloat], to: [CGFloat], progress: CGFloat, size: CGSize) -> Path {
    let path = Path()
    for corner in 0..<4 {
        let pointX =
            (from[corner * 2] + (to[corner * 2] - from[corner * 2]) * progress) * size.width
        let pointY =
            (from[corner * 2 + 1] + (to[corner * 2 + 1] - from[corner * 2 + 1]) * progress)
            * size.height
        if corner == 0 { path.moveTo(pointX, pointY) } else { path.lineTo(pointX, pointY) }
    }
    path.close()
    return path
}

/// Magnifying glass.
@Composable
public func SearchIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        scope.drawCircle(
            ink,
            radius: width * 0.3,
            center: CGPoint(x: width * 0.42, y: height * 0.42),
            style: .stroke(width: iconStroke),
        )
        scope.drawLine(
            ink,
            start: CGPoint(x: width * 0.64, y: height * 0.64),
            end: CGPoint(x: width * 0.92, y: height * 0.92),
            strokeWidth: iconStroke,
            cap: .round,
        )
    }
}

/// Gear: eight teeth around a ring.
@Composable
public func GearIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let middle = scope.center
        // Each tooth is a short thick line from the ring outwards, rotated around the centre.
        for tooth in 0..<8 {
            scope.rotate(CGFloat(tooth) * 45, pivot: middle) {
                scope.drawLine(
                    ink,
                    start: CGPoint(x: middle.x, y: middle.y - width * 0.3),
                    end: CGPoint(x: middle.x, y: middle.y - width * 0.48),
                    strokeWidth: width * 0.17,
                )
            }
        }
        scope.drawCircle(
            ink,
            radius: width * 0.29,
            center: middle,
            style: .stroke(width: width * 0.14),
        )
    }
}

/// Microphone: capsule, stem and base.
@Composable
public func MicIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        scope.drawRoundRect(
            ink,
            topLeft: CGPoint(x: width * 0.34, y: height * 0.05),
            size: CGSize(width: width * 0.32, height: height * 0.55),
            cornerRadius: width * 0.16,
            style: .stroke(width: iconStroke),
        )
        scope.drawLine(
            ink,
            start: CGPoint(x: width * 0.5, y: height * 0.6),
            end: CGPoint(x: width * 0.5, y: height * 0.88),
            strokeWidth: iconStroke,
            cap: .round,
        )
        scope.drawLine(
            ink,
            start: CGPoint(x: width * 0.3, y: height * 0.92),
            end: CGPoint(x: width * 0.7, y: height * 0.92),
            strokeWidth: iconStroke,
            cap: .round,
        )
    }
}

/// A house: roof, walls and a door.
@Composable
public func HomeIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        drawStrokes(
            scope,
            ink,
            [
                [(0.06, 0.48), (0.5, 0.1), (0.94, 0.48)],
                [(0.18, 0.4), (0.18, 0.9), (0.82, 0.9), (0.82, 0.4)],
                [(0.4, 0.9), (0.4, 0.62), (0.6, 0.62), (0.6, 0.9)],
            ],
            width: width,
            height: height,
        )
    }
}

/// A strip of film: a frame with holes down both sides.
@Composable
public func MoviesIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        scope.drawRoundRect(
            ink,
            topLeft: CGPoint(x: width * 0.08, y: height * 0.12),
            size: CGSize(width: width * 0.84, height: height * 0.76),
            cornerRadius: width * 0.1,
            style: .stroke(width: iconStroke),
        )
        drawStrokes(
            scope,
            ink,
            [
                [(0.3, 0.12), (0.3, 0.88)], [(0.7, 0.12), (0.7, 0.88)], [(0.3, 0.5), (0.7, 0.5)],
                [(0.08, 0.37), (0.3, 0.37)], [(0.08, 0.63), (0.3, 0.63)],
                [(0.7, 0.37), (0.92, 0.37)], [(0.7, 0.63), (0.92, 0.63)],
            ],
            width: width,
            height: height,
        )
    }
}

/// A television with its two aerials.
@Composable
public func ShowsIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        scope.drawRoundRect(
            ink,
            topLeft: CGPoint(x: width * 0.08, y: height * 0.32),
            size: CGSize(width: width * 0.84, height: height * 0.6),
            cornerRadius: width * 0.12,
            style: .stroke(width: iconStroke),
        )
        drawStrokes(
            scope,
            ink,
            [[(0.28, 0.06), (0.5, 0.3), (0.72, 0.06)]],
            width: width,
            height: height,
        )
    }
}

/// Head and shoulders.
@Composable
public func PersonIcon(modifier: Modifier = .empty, color: Color? = nil) {
    let ink = color ?? LocalGlassColors.current.onGlass
    Canvas(modifier.size(glassIconSize)) { scope in
        let width = scope.size.width
        let height = scope.size.height
        scope.drawCircle(
            ink,
            radius: width * 0.2,
            center: CGPoint(x: width * 0.5, y: height * 0.3),
            style: .stroke(width: iconStroke),
        )
        scope.drawArc(
            ink,
            startAngle: 180,
            sweepAngle: 180,
            useCenter: false,
            topLeft: CGPoint(x: width * 0.14, y: height * 0.62),
            size: CGSize(width: width * 0.72, height: height * 0.6),
            style: .stroke(width: iconStroke),
        )
    }
}

/// Lines through points given as fractions of the icon, with round ends.
private func drawStrokes(
    _ scope: DrawScope,
    _ ink: Color,
    _ lines: [[(CGFloat, CGFloat)]],
    width: CGFloat,
    height: CGFloat,
) {
    for points in lines {
        for (from, to) in zip(points, points.dropFirst()) {
            scope.drawLine(
                ink,
                start: CGPoint(x: width * from.0, y: height * from.1),
                end: CGPoint(x: width * to.0, y: height * to.1),
                strokeWidth: iconStroke,
                cap: .round,
            )
        }
    }
}

/// Triangle `height` tall between `left` and `right`, flat side on the left, point on the right at
/// mid height.
private func triangle(left: CGFloat, right: CGFloat, height: CGFloat) -> Path {
    let path = Path()
    path.moveTo(left, 0)
    path.lineTo(right, height / 2)
    path.lineTo(left, height)
    path.close()
    return path
}
