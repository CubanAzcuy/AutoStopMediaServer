import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

extension Modifier {
    /// The one way the app draws glass: `hazeGlass` with a `GlassStyle`, then the tint and a thin
    /// white edge. Where glass can't blur live (Android 12 and older, Linux) it is `frostedGlass`,
    /// at the same blur. `solidBlur`: none of the sharp picture shows through. Without it a small
    /// element mixes some in, which leaves text under a tab bar readable through it.
    public __consuming func hourGlass(
        _ hazeState: HazeState,
        shape: Shape,
        tint: Color,
        blurRadius: CGFloat = 12,
        borderAlpha: Float = 0,
        solidBlur: Bool = false,
        file: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column,
    ) -> Modifier {
        let glass: Modifier
        if liveGlassSupported {
            // The tint is drawn on top: the shader's own barely shows, and both ways should look
            // alike. By the picture, not the system's light or dark mode, which is what `.regular`
            // goes by: light glass would wash out white text.
            let base =
                LocalGlassColors.current.isDark ? GlassStyle.regularDark : GlassStyle.regularLight
            let style = base.then {
                $0.shape(shape)
                $0.tint(Color(0, 0, 0, 0))
                $0.blurRadius(blurRadius)
                if solidBlur { $0.optics { $0.depth = .fixed(1) } }
            }
            // At half size each way: a blur this wide looks the same, and it is a quarter of the
            // pixels to blur in every frame.
            glass = self.hazeGlass(hazeState, style: style, performanceMode: .Performance)
                .background(tint, shape: shape)
        } else {
            glass = self.frostedGlass(
                shape: shape,
                tint: tint,
                blurRadius: blurRadius,
                file: file,
                line: line,
                column: column,
            )
        }
        return borderAlpha > 0
            ? glass.border(1, Color(1, 1, 1, borderAlpha), shape: shape) : glass
    }

    /// `hourGlass` for a flat strip that comes and goes: `amount` (0 to 1), read only while
    /// drawing, fades the blur and the tint. At 0 nothing is drawn and nothing is blurred. The
    /// chain is the same whatever the amount.
    public __consuming func fadingGlass(
        _ hazeState: HazeState,
        tint: Color,
        blurRadius: CGFloat,
        amount: @escaping () -> Float,
        file: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column,
    ) -> Modifier {
        guard liveGlassSupported else {
            return frostedGlass(
                shape: .rectangle,
                tint: tint,
                blurRadius: blurRadius,
                amount: amount,
                file: file,
                line: line,
                column: column,
            )
        }
        let base =
            LocalGlassColors.current.isDark ? GlassStyle.regularDark : GlassStyle.regularLight
        let style = base.then {
            $0.shape(.rectangle)
            $0.tint(Color(0, 0, 0, 0))
            $0.blurRadius(blurRadius)
            $0.optics { $0.depth = .fixed(1) }
            // Haze draws no glass at all at alpha 0.
            $0.alpha(CGFloat(amount()))
        }
        return hazeGlass(hazeState, style: style, performanceMode: .Performance)
            .drawBehind(file: file, line: line, column: column) { scope in
                let shown = amount()
                if shown > 0 { scope.drawRect(tint.copy(alpha: tint.a * shown)) }
            }
    }

    /// Marks what glass blurs. Where nothing reads it, it does nothing, so the screen isn't
    /// recorded into an extra layer. `zIndex`: content drawn over the background that is a source
    /// of the same state (what scrolls under a tab bar) takes 1, so glass inside it still blurs
    /// only the background.
    public __consuming func glassSource(_ hazeState: HazeState, zIndex: CGFloat = 0) -> Modifier {
        liveGlassSupported ? hazeSource(hazeState, zIndex: zIndex) : self
    }

    /// Glass that fakes the blur: it draws the part of a blurred copy of the background picture
    /// that lies behind this element, then the tint. Without a picture, or until its copy is ready,
    /// it is tint only.
    public __consuming func frostedGlass(
        shape: Shape,
        tint: Color,
        blurRadius: CGFloat,
        amount: (() -> Float)? = nil,
        file: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column,
    ) -> Modifier {
        let background = LocalGlassBackground.current
        let frame = LocalGlassFrame.current
        let windowSize = LocalWindowInfo.current.containerSize
        let areaSize = frame == nil ? windowSize : frame?.size.value
        let scale = cropScale(background?.pixels, areaSize)
        let radius = Int((blurRadius / scale).rounded())
        let position = remember(file: file, line: line, column: column) {
            mutableStateOf(CGPoint.zero)
        }
        let blurred = rememberBlurred(
            background,
            radius: radius,
            ready: areaSize != nil,
            at: SourcePosition(file: file, line: line, column: column),
        )
        return onGloballyPositioned(file: file, line: line, column: column) { coordinates in
            position.value = coordinates.positionInWindow
        }
        .clip(shape)
        .drawBehind(file: file, line: line, column: column) { scope in
            let shown = amount?() ?? 1
            if shown <= 0 { return }
            if let picture = blurred.value, let areaSize, let source = background?.pixels {
                let place = PicturePlace(
                    areaTopLeft: frame?.topLeft.value ?? .zero,
                    areaSize: areaSize,
                    here: position.value,
                )
                drawPicture(
                    picture,
                    sized: source,
                    scale: scale,
                    at: place,
                    in: scope,
                    alpha: shown,
                )
            }
            scope.drawRect(tint.copy(alpha: tint.a * shown))
        }
    }
}

/// The picture is drawn cropped to fill its area: how many points one of its pixels covers.
private func cropScale(_ picture: PixelImage?, _ areaSize: CGSize?) -> CGFloat {
    guard let picture, let areaSize, areaSize.width > 0, areaSize.height > 0 else { return 1 }
    return max(areaSize.width / CGFloat(picture.width), areaSize.height / CGFloat(picture.height))
}

/// The picture's area, and where this element is in the window.
private struct PicturePlace {
    let areaTopLeft: CGPoint
    let areaSize: CGSize
    let here: CGPoint
}

/// Placed as the picture itself (centred and cropped in its area), shifted to show the patch behind
/// this element.
private func drawPicture(
    _ picture: ImageBitmap,
    sized source: PixelImage,
    scale: CGFloat,
    at place: PicturePlace,
    in scope: DrawScope,
    alpha: Float,
) {
    let drawn = CGSize(
        width: CGFloat(source.width) * scale,
        height: CGFloat(source.height) * scale,
    )
    let topLeft = CGPoint(
        x: place.areaTopLeft.x + (place.areaSize.width - drawn.width) / 2 - place.here.x,
        y: place.areaTopLeft.y + (place.areaSize.height - drawn.height) / 2 - place.here.y,
    )
    scope.drawImage(
        picture,
        srcOffset: .zero,
        srcSize: CGSize(width: picture.width, height: picture.height),
        dstOffset: topLeft,
        dstSize: drawn,
        alpha: CGFloat(alpha),
    )
}

/// Where in the source a modifier was asked for, which is what it remembers by.
private struct SourcePosition {
    let file: StaticString
    let line: UInt
    let column: UInt
}

/// The background's blurred copy; nil until it's ready.
private func rememberBlurred(
    _ background: GlassBackground?,
    radius: Int,
    ready: Bool,
    at source: SourcePosition,
) -> MutableState<ImageBitmap?> {
    let pictureId = background.map { ObjectIdentifier($0).hashValue } ?? 0
    let blurred = remember(
        pictureId,
        radius,
        file: source.file,
        line: source.line,
        column: source.column,
    ) { mutableStateOf(background?.cachedBlur(radius)) }
    LaunchedEffect(
        pictureId,
        radius,
        file: source.file,
        line: source.line,
        column: source.column,
    ) { _ in
        guard blurred.value == nil, let background, ready else { return }
        let pixels = background.pixels
        // A box blur takes tens of milliseconds on the SHIELD: not on the main thread.
        let result = await Task.detached { pixels.blurred(radius: Double(radius)) }.value
        blurred.value = background.keep(result, radius: radius)
    }
    return blurred
}
