import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The icons of the app's tabs.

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
