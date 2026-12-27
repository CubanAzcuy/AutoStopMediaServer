import SwiftMultiplatform
import SwiftMultiplatformRuntime

extension Modifier {
    /// The one way the app draws glass: `hazeGlass` with a `GlassStyle`, then the tint and a thin white edge. Where glass can't blur live
    /// (Android 12 and older, Linux) it is `frostedGlass`, at the same blur.
    /// `solidBlur`: none of the sharp picture shows through. Without it a small element mixes some in, which leaves text under a tab bar
    /// readable through it.
    public __consuming func hourGlass(_ hazeState: HazeState, shape: Shape, tint: Color, blurRadius: CGFloat = 12, borderAlpha: Float = 0,
                                      solidBlur: Bool = false, file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> Modifier {
        let glass: Modifier
        if liveGlassSupported {
            // The tint is drawn on top: the shader's own barely shows, and both ways should look alike.
            // By the picture, not the system's light or dark mode, which is what `.regular` goes by: light glass would wash out white text.
            let base = LocalGlassColors.current.isDark ? GlassStyle.regularDark : GlassStyle.regularLight
            let style = base.then {
                $0.shape(shape)
                $0.tint(Color(0, 0, 0, 0))
                $0.blurRadius(blurRadius)
                if solidBlur { $0.optics { $0.depth = .fixed(1) } }
            }
            // At half size each way: a blur this wide looks the same, and it is a quarter of the pixels to blur in every frame.
            glass = self.hazeGlass(hazeState, style: style, performanceMode: .Performance).background(tint, in: shape)
        } else {
            glass = self.frostedGlass(shape: shape, tint: tint, blurRadius: blurRadius, file: file, line: line, column: column)
        }
        return borderAlpha > 0 ? glass.border(1, Color(1, 1, 1, borderAlpha), shape: shape) : glass
    }

    /// Marks what glass blurs. Where nothing reads it, it does nothing, so the screen isn't recorded into an extra layer.
    /// `zIndex`: content drawn over the background that is a source of the same state (what scrolls under a tab bar) takes 1, so glass
    /// inside it still blurs only the background.
    public __consuming func glassSource(_ hazeState: HazeState, zIndex: CGFloat = 0) -> Modifier {
        liveGlassSupported ? hazeSource(hazeState, zIndex: zIndex) : self
    }

    /// Glass that fakes the blur: it draws the part of a blurred copy of the background picture that lies behind this element, then the
    /// tint. Without a picture, or until its copy is ready, it is tint only.
    public __consuming func frostedGlass(shape: Shape, tint: Color, blurRadius: CGFloat,
                                         file: StaticString = #fileID, line: UInt = #line, column: UInt = #column) -> Modifier {
        let background = LocalGlassBackground.current
        let frame = LocalGlassFrame.current
        let windowSize = LocalWindowInfo.current.containerSize
        let areaSize = frame == nil ? windowSize : frame?.size.value
        let scale = cropScale(background?.pixels, areaSize)
        let radius = Int((blurRadius / scale).rounded())
        let pictureId = background.map { ObjectIdentifier($0).hashValue } ?? 0
        let position = remember(file: file, line: line, column: column) { mutableStateOf(CGPoint.zero) }
        let blurred = remember(pictureId, radius, file: file, line: line, column: column) { mutableStateOf(background?.cachedBlur(radius)) }
        LaunchedEffect(pictureId, radius, file: file, line: line, column: column) { _ in
            guard blurred.value == nil, let background, areaSize != nil else { return }
            let pixels = background.pixels
            // A box blur takes tens of milliseconds on the SHIELD: not on the main thread.
            let result = await Task.detached { pixels.blurred(radius: Double(radius)) }.value
            blurred.value = background.keep(result, radius: radius)
        }
        return onGloballyPositioned(file: file, line: line, column: column) { coordinates in position.value = coordinates.positionInWindow }
            .clip(shape)
            .drawBehind(file: file, line: line, column: column) { scope in
                if let picture = blurred.value, let areaSize, let source = background?.pixels {
                    // Placed as the picture itself (centred and cropped in its area), shifted to show the patch behind this element.
                    let areaTopLeft = frame?.topLeft.value ?? .zero
                    let drawn = CGSize(width: CGFloat(source.width) * scale, height: CGFloat(source.height) * scale)
                    let topLeft = CGPoint(x: areaTopLeft.x + (areaSize.width - drawn.width) / 2 - position.value.x,
                                          y: areaTopLeft.y + (areaSize.height - drawn.height) / 2 - position.value.y)
                    scope.drawImage(picture, srcOffset: .zero, srcSize: CGSize(width: picture.width, height: picture.height),
                                    dstOffset: topLeft, dstSize: drawn)
                }
                scope.drawRect(tint)
            }
    }
}

/// The picture is drawn cropped to fill its area: how many points one of its pixels covers.
private func cropScale(_ picture: PixelImage?, _ areaSize: CGSize?) -> CGFloat {
    guard let picture, let areaSize, areaSize.width > 0, areaSize.height > 0 else { return 1 }
    return max(areaSize.width / CGFloat(picture.width), areaSize.height / CGFloat(picture.height))
}
