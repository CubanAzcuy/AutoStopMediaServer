import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Common Sense Media's green.
public let commonSenseGreen = rgb(0x34A853)

/// The mark when the age is your own, set over Common Sense's.
public let ownAgeRed = rgb(0xE5483B)

/// The ring's gap, where the check's long stroke leaves it (degrees, 0 = 3 o'clock, clockwise).
private let gapStartDegrees: CGFloat = -25
private let ringSweepDegrees: CGFloat = 315

/// Common Sense Media's mark: a ring, open at the top right, with a check through the gap.
/// `checkColor`: white on a dark background, dark on a light one. `ringColor`: their green, or
/// `ownAgeRed` when the age shown is your own.
@Composable
public func CommonSenseMark(
    modifier: Modifier = .empty,
    size: CGFloat = 22,
    checkColor: Color = Color(1, 1, 1),
    ringColor: Color = commonSenseGreen,
) {
    Canvas(modifier.size(size)) { scope in
        let side = min(scope.size.width, scope.size.height)
        let stroke = side * 0.1
        let radius = side * 0.36
        let center = CGPoint(x: side * 0.47, y: side * 0.54)
        // The check: a short stroke down to the corner, a long one up through the gap.
        let check = Path()
        check.moveTo(side * 0.33, side * 0.50)
        check.lineTo(side * 0.48, side * 0.65)
        check.lineTo(side * 0.88, side * 0.18)
        scope.drawArc(
            ringColor,
            startAngle: gapStartDegrees,
            sweepAngle: ringSweepDegrees,
            useCenter: false,
            topLeft: CGPoint(x: center.x - radius, y: center.y - radius),
            size: CGSize(width: radius * 2, height: radius * 2),
            style: Stroke(width: stroke),
        )
        scope.drawPath(
            check,
            color: checkColor,
            style: Stroke(width: stroke, cap: .round, join: .round),
        )
    }
}
