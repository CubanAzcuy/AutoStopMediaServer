#if os(Linux)
import CoreUILogic
import Foundation
import SwiftMultiplatform

// The drawn scene as a picture, with the library's canvas, which only works on the main thread.
// Linux only: Android paints it away from the main thread (`android/PlatformScene.swift`), Apple
// with Core Graphics (`apple/PlatformScene.swift`).

/// `scene` drawn `width` by `height` pixels.
@MainActor
func paintedScene(_ scene: GeometricScene, width: Int, height: Int) async -> ImageBitmap? {
    guard let bitmap = ImageBitmap(width: width, height: height) else { return nil }
    let dp = CGFloat(max(width, height)) / sceneLongSideDp
    let size = CGSize(width: CGFloat(width) / dp, height: CGFloat(height) / dp)
    CanvasDrawScope()
        .draw(Density(density: dp), .ltr, Canvas(bitmap), size) { scope in
            drawGradient(scope, scene)
            drawGlows(scope, scene)
            drawLines(scope, scene)
            drawShapes(scope, scene)
            drawConstellation(scope, scene)
        }
    return bitmap
}

private func sceneColor(_ rgb: UInt32, _ alpha: Float) -> Color {
    Color(
        Float((rgb >> 16) & 0xFF) / 255,
        Float((rgb >> 8) & 0xFF) / 255,
        Float(rgb & 0xFF) / 255,
        alpha,
    )
}

private func place(_ point: ScenePoint, _ size: CGSize) -> CGPoint {
    CGPoint(x: CGFloat(point.x) * size.width, y: CGFloat(point.y) * size.height)
}

private func drawGradient(_ scope: DrawScope, _ scene: GeometricScene) {
    let radians = CGFloat(scene.angle) * .pi / 180
    let reach = hypot(scope.size.width, scope.size.height) / 2
    let halfSpan = CGPoint(x: cos(radians) * reach, y: sin(radians) * reach)
    let start = CGPoint(x: scope.center.x - halfSpan.x, y: scope.center.y - halfSpan.y)
    let end = CGPoint(x: scope.center.x + halfSpan.x, y: scope.center.y + halfSpan.y)
    scope.drawRect(
        Brush.linearGradient(scene.base.map { sceneColor($0, 1) }, start: start, end: end)
    )
}

private func drawGlows(_ scope: DrawScope, _ scene: GeometricScene) {
    let unit = max(scope.size.width, scope.size.height)
    for glow in scene.glows {
        let center = place(glow.center, scope.size)
        let radius = CGFloat(glow.radius) * unit
        scope.drawCircle(
            Brush.radialGradient(
                [sceneColor(glow.color.rgb, glow.color.alpha), sceneColor(0, 0)],
                center: center,
                radius: radius,
            ),
            radius: radius,
            center: center,
        )
    }
}

private func drawLines(_ scope: DrawScope, _ scene: GeometricScene) {
    for line in scene.lines {
        scope.drawLine(
            sceneColor(line.color.rgb, line.color.alpha),
            start: place(line.from, scope.size),
            end: place(line.to, scope.size),
            strokeWidth: CGFloat(line.width),
            cap: .round,
        )
    }
}

private func drawShapes(_ scope: DrawScope, _ scene: GeometricScene) {
    let unit = max(scope.size.width, scope.size.height)
    for shape in scene.shapes {
        let center = place(shape.center, scope.size)
        let radius = CGFloat(shape.size) * unit
        let color = sceneColor(shape.color.rgb, shape.color.alpha)
        let style: DrawStyle = shape.filled ? .fill : .stroke(width: 1.5)
        scope.rotate(CGFloat(shape.rotation), pivot: center) {
            switch shape.kind {
                case .ring, .circle:
                    scope.drawCircle(color, radius: radius, center: center, style: style)
                case .polygon:
                    scope.drawPath(
                        polygon(center, radius: radius, sides: shape.sides),
                        color: color,
                        style: style,
                    )
                case .roundedSquare:
                    scope.drawRoundRect(
                        color,
                        topLeft: CGPoint(x: center.x - radius, y: center.y - radius),
                        size: CGSize(width: radius * 2, height: radius * 2),
                        cornerRadius: radius * 0.25,
                        style: style,
                    )
            }
        }
    }
}

/// Regular polygon with `sides` corners around `center`, `radius` out.
private func polygon(_ center: CGPoint, radius: CGFloat, sides: Int) -> Path {
    let path = Path()
    for corner in 0..<sides {
        let angle = 2 * CGFloat.pi * CGFloat(corner) / CGFloat(sides) - .pi / 2
        let x = center.x + radius * cos(angle)
        let y = center.y + radius * sin(angle)
        if corner == 0 { path.moveTo(x, y) } else { path.lineTo(x, y) }
    }
    path.close()
    return path
}

private func drawConstellation(_ scope: DrawScope, _ scene: GeometricScene) {
    for link in scene.links {
        scope.drawLine(
            sceneColor(scene.starColor, 0.22),
            start: place(scene.stars[link.from], scope.size),
            end: place(scene.stars[link.to], scope.size),
            strokeWidth: 1,
        )
    }
    for star in scene.stars {
        scope.drawCircle(
            sceneColor(scene.starColor, 0.7),
            radius: 2.2,
            center: place(star, scope.size),
        )
    }
}
#endif
