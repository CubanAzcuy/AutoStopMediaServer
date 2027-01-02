import CoreGraphics
import CoreUILogic
import Foundation
import SwiftMultiplatform

// The drawn scene as a picture, with Core Graphics. Android and Linux draw the same in
// `GeometricSceneCanvas.swift`.

/// `scene` drawn `width` by `height` pixels.
func geometricPicture(_ scene: GeometricScene, width: Int, height: Int) -> ImageBitmap? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        )
    else { return nil }
    let dp = CGFloat(max(width, height)) / sceneLongSideDp
    let size = CGSize(width: CGFloat(width) / dp, height: CGFloat(height) / dp)
    // From here down is down, and a unit is a dp.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: dp, y: -dp)
    drawGradient(context, space, scene, size)
    drawGlows(context, space, scene, size)
    drawLines(context, scene, size)
    drawShapes(context, scene, size)
    drawConstellation(context, scene, size)
    return context.makeImage().map { ImageBitmap(cgImage: $0) }
}

private func sceneColor(_ rgb: UInt32, _ alpha: Float) -> CGColor {
    CGColor(
        srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
        green: CGFloat((rgb >> 8) & 0xFF) / 255,
        blue: CGFloat(rgb & 0xFF) / 255,
        alpha: CGFloat(alpha),
    )
}

private func place(_ point: ScenePoint, _ size: CGSize) -> CGPoint {
    CGPoint(x: CGFloat(point.x) * size.width, y: CGFloat(point.y) * size.height)
}

private func drawGradient(
    _ context: CGContext,
    _ space: CGColorSpace,
    _ scene: GeometricScene,
    _ size: CGSize,
) {
    let radians = CGFloat(scene.angle) * .pi / 180
    let reach = hypot(size.width, size.height) / 2
    let middle = CGPoint(x: size.width / 2, y: size.height / 2)
    let halfSpan = CGPoint(x: cos(radians) * reach, y: sin(radians) * reach)
    let colors = scene.base.map { sceneColor($0, 1) } as CFArray
    guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil) else {
        return
    }
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: middle.x - halfSpan.x, y: middle.y - halfSpan.y),
        end: CGPoint(x: middle.x + halfSpan.x, y: middle.y + halfSpan.y),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation],
    )
}

private func drawGlows(
    _ context: CGContext,
    _ space: CGColorSpace,
    _ scene: GeometricScene,
    _ size: CGSize,
) {
    let unit = max(size.width, size.height)
    for glow in scene.glows {
        let colors = [sceneColor(glow.color.rgb, glow.color.alpha), sceneColor(0, 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil) else {
            continue
        }
        let center = place(glow.center, size)
        context.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: CGFloat(glow.radius) * unit,
            options: [],
        )
    }
}

private func drawLines(_ context: CGContext, _ scene: GeometricScene, _ size: CGSize) {
    context.setLineCap(.round)
    for line in scene.lines {
        context.setStrokeColor(sceneColor(line.color.rgb, line.color.alpha))
        context.setLineWidth(CGFloat(line.width))
        context.strokeLineSegments(between: [place(line.from, size), place(line.to, size)])
    }
}

private func drawShapes(_ context: CGContext, _ scene: GeometricScene, _ size: CGSize) {
    let unit = max(size.width, size.height)
    context.setLineCap(.butt)
    context.setLineWidth(1.5)
    for shape in scene.shapes {
        let center = place(shape.center, size)
        let radius = CGFloat(shape.size) * unit
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: CGFloat(shape.rotation) * .pi / 180)
        context.addPath(outline(shape, radius: radius))
        if shape.filled {
            context.setFillColor(sceneColor(shape.color.rgb, shape.color.alpha))
            context.fillPath()
        } else {
            context.setStrokeColor(sceneColor(shape.color.rgb, shape.color.alpha))
            context.strokePath()
        }
        context.restoreGState()
    }
}

/// The shape's edge around the origin.
private func outline(_ shape: SceneShape, radius: CGFloat) -> CGPath {
    let square = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
    switch shape.kind {
        case .ring, .circle:
            return CGPath(ellipseIn: square, transform: nil)
        case .roundedSquare:
            return CGPath(
                roundedRect: square,
                cornerWidth: radius * 0.25,
                cornerHeight: radius * 0.25,
                transform: nil,
            )
        case .polygon:
            let path = CGMutablePath()
            for corner in 0..<shape.sides {
                let angle = 2 * CGFloat.pi * CGFloat(corner) / CGFloat(shape.sides) - .pi / 2
                let point = CGPoint(x: radius * cos(angle), y: radius * sin(angle))
                if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
    }
}

private func drawConstellation(_ context: CGContext, _ scene: GeometricScene, _ size: CGSize) {
    context.setLineWidth(1)
    context.setStrokeColor(sceneColor(scene.starColor, 0.22))
    for link in scene.links {
        context.strokeLineSegments(between: [
            place(scene.stars[link.from], size), place(scene.stars[link.to], size),
        ])
    }
    context.setFillColor(sceneColor(scene.starColor, 0.7))
    for star in scene.stars {
        let center = place(star, size)
        context.fillEllipse(
            in: CGRect(x: center.x - 2.2, y: center.y - 2.2, width: 4.4, height: 4.4)
        )
    }
}
