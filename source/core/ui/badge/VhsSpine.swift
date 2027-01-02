import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

// A VHS tape seen from its spine, the way tapes stand on a shelf.

/// The black plastic of the cassette, its slot and its lip.
private let cassetteBlack = rgb(0x111111)
private let cassetteSlot = rgb(0x2A2A2A)
private let cassetteLip = rgb(0x050505)
/// What a rental case's label is printed in.
private let rentalInk = rgb(0x141414)

/// A little shading: lighter at the top, scuffed darker at the bottom, like card stock. One for all
/// spines: they are the same size.
private let cardStock = Brush.verticalGradient([
    Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), Color(0, 0, 0, 0.22),
])

/// The size the title art is loaded at, on a spine of the couch width.
private let logoMaxWidth = 320
private let logoMaxHeight = 120

/// A spine in the movie's colours with its title art running down it, a picture window, its badges
/// (rating, resolution, HDR) at the foot, and the black plastic of the cassette below. Every spine
/// at the same `width` is the same size (about 5.6× as tall), so a shelf of them lines up.
///
/// - `look.logoUrl`: the title art, turned on its side. Until it's loaded, or without it, `title`
///   is written down the spine in the display font.
/// - `look.posterUrl`: the window's picture, cropped square.
/// - `look.color`: the spine's colour, known up front. Nil: a rental case instead of waiting on the
///   picture: a white label with the title and `look.category` printed down it and a barcode. Text
///   turns black on light colours.
/// - `look.badges`: stacked at the foot.
@Composable
public func VhsSpine(
    _ title: String,
    look: SpineLook,
    modifier: Modifier = .empty,
    width: CGFloat = CGFloat(vhsCouchSpineWidth),
) {
    let ink = spineTakesBlackInk(color: look.color) ? Color(0, 0, 0) : Color(1, 1, 1)
    let pad = width * 0.1
    let shape = Shape.rounded(width * 0.04)
    Column(
        modifier
            .width(width)
            .aspectRatio(1 / CGFloat(vhsSpineAspect))
            .clip(shape)
            .background(rgb(look.color ?? rentalPaper))
            .background(cardStock)
            .border(1, Color(0, 0, 0, 0.25), shape: shape),
        horizontalAlignment: .center,
    ) {
        // The picture window, near the top like a label.
        if let picture = look.posterUrl {
            RemoteImage(
                picture,
                contentDescription: nil,
                modifier: Modifier.empty
                    .padding(start: pad, top: pad, end: pad)
                    .fillMaxWidth()
                    .aspectRatio(1)
                    .border(1, ink.copy(alpha: 0.6)),
            )
        }
        // A rental case: the title printed down the label, with its category and a barcode.
        if look.color == nil {
            RentalLabel(
                title,
                category: look.category,
                width: width,
                modifier: Modifier.empty.weight(1).fillMaxWidth().padding(vertical: pad),
            )
            Barcode(seed: title, modifier: Modifier.empty.width(width * 0.64).height(width * 0.9))
        } else {
            Box(
                Modifier.empty.weight(1).fillMaxWidth()
                    .padding(horizontal: width * 0.08, vertical: pad),
                contentAlignment: .center,
            ) {
                TitleDownSpine(title, logoUrl: look.logoUrl, ink: ink, width: width)
            }
        }
        // The foot: the title's badges, stacked (in place of the printed VHS logos).
        Column(
            Modifier.empty.fillMaxWidth().padding(pad),
            verticalArrangement: .spacedBy(width * 0.06),
            horizontalAlignment: .center,
        ) {
            for badge in look.badges {
                // 40% of the spine's width (16 on a 40 spine), for reading from the couch. A wide
                // one ("TV-MA", "DV 7") shrinks to fit across the spine rather than being cut off.
                // A resolution is two letters, which always fit: it isn't measured for that.
                key(badge) {
                    MediaBadgeView(
                        badge,
                        modifier: badge.isResolution ? .empty : Modifier.empty.shrinkToFitWidth(),
                        height: width * 0.4,
                    )
                }
            }
        }
        CassetteFoot(width: width)
    }
}

/// A tape before it is filled in: the spine's box and colour, and the title down it where
/// `VhsSpine` has it. No pictures, badges, barcode or drawing, and nothing in it is measured: every
/// size comes from `width`.
@Composable
public func VhsStub(_ title: String, look: SpineLook, width: CGFloat) {
    let ink =
        look.color == nil
        ? rentalInk : spineTakesBlackInk(color: look.color) ? Color(0, 0, 0) : Color(1, 1, 1)
    let pad = width * 0.1
    let shape = Shape.rounded(width * 0.04)
    let height = width * CGFloat(vhsSpineAspect)
    // What `VhsSpine` has above the title (the window) and below it (a rental case's barcode, the
    // badges, the foot).
    let above = (look.posterUrl == nil ? 0 : width - pad) + pad
    let badges = CGFloat(look.badges.count)
    let below =
        (look.color == nil ? width * 0.9 : 0) + pad * 2 + badges * width * 0.4 + max(badges - 1, 0)
        * width * 0.06 + width * 0.2 + pad
    let density = LocalDensity.current
    // Each case's lettering as the whole tape has it (`RentalLabel`, `WrittenTitle`), so that
    // nothing moves when it fills in.
    let size = density.toSp(
        width
            * (look.color == nil
                ? (title.count > 16 ? 0.34 : 0.42) : (title.count > 14 ? 0.42 : 0.56))
    )
    let style =
        look.color == nil
        ? TextStyle(
            color: ink,
            fontSize: size,
            fontWeight: .Bold,
            fontFamily: .SansSerif,
            textAlign: .center,
            lineHeight: size,
        )
        : LocalAppTypography.current.displaySmall.copy(
            color: ink,
            fontSize: size,
            letterSpacing: .em(0.04),
            textAlign: .center,
        )
    // A rental case's category is a second line, beside the title, which so stands off the middle.
    let aside = look.color == nil && look.category != nil ? width * 0.11 : 0
    Box(
        Modifier.empty
            .width(width)
            .height(height)
            .clip(shape)
            .background(rgb(look.color ?? rentalPaper))
            .background(cardStock)
            .border(1, Color(0, 0, 0, 0.25), shape: shape),
        contentAlignment: .center,
    ) {
        BasicText(
            look.color == nil ? title : title.uppercased(),
            modifier: Modifier.empty.offset(x: aside, y: (above - below) / 2)
                .requiredWidth(max(height - above - below, width)).rotate(90),
            style: style,
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
}

/// The title art turned on its side; the name in capitals while it loads, or if there is none, or
/// it failed.
@Composable
private func TitleDownSpine(_ title: String, logoUrl: String?, ink: Color, width: CGFloat) {
    if let logoUrl {
        let scale = Double(width) / vhsCouchSpineWidth
        let logo = rememberAsyncImagePainter(
            request: ImageRequest(urlString: logoUrl)
                .resized(
                    ImageSize(
                        width: .pixels(Int(Double(logoMaxWidth) * scale)),
                        height: .pixels(Int(Double(logoMaxHeight) * scale)),
                    )
                )
        )
        // Not until the picture can be drawn: it loads a moment before that.
        if logo.currentPainter.value != nil {
            Image(
                painter: logo,
                contentDescription: title,
                modifier: Modifier.empty.sideways().fillMaxSize(),
                contentScale: .fit,
            )
        } else {
            WrittenTitle(title, ink: ink, width: width)
        }
    } else {
        WrittenTitle(title, ink: ink, width: width)
    }
}

/// `title` in capitals down the spine, in the display font.
@Composable
private func WrittenTitle(_ title: String, ink: Color, width: CGFloat) {
    let size = LocalDensity.current.toSp(width * (title.count > 14 ? 0.42 : 0.56))
    BasicText(
        title.uppercased(),
        modifier: Modifier.empty.sideways(),
        style: LocalAppTypography.current.displaySmall.copy(
            color: ink,
            fontSize: size,
            letterSpacing: .em(0.04),
        ),
        overflow: .ellipsis,
        maxLines: 1,
    )
}

/// The "VHS" mark from a tape's spine: the letters in the spine's ink, or in a box (`boxed`), like
/// the logo printed at the bottom of most spines.
@Composable
public func VhsMark(ink: Color = Color(1, 1, 1), height: CGFloat = 16, boxed: Bool = false) {
    let size = LocalDensity.current.toSp(height * 0.72)
    Box(
        Modifier.empty
            .height(height)
            .border(boxed ? height * 0.08 : 0, ink.copy(alpha: boxed ? 1 : 0))
            .padding(horizontal: boxed ? height * 0.25 : 0),
        contentAlignment: .center,
    ) {
        BasicText(
            "VHS",
            style: TextStyle(
                fontSize: size,
                fontWeight: .Black,
                fontFamily: .SansSerif,
                letterSpacing: .em(0.02),
                lineHeight: size,
            ),
            maxLines: 1,
            color: { ink },
        )
    }
}

/// The black plastic of the cassette below the box, with the notch the reels' door leaves. Drawn on
/// a Spacer with drawWithCache: the shapes are worked out once per size, no Canvas node. Its size
/// is said in numbers, so that on the web it is drawn along with the spine, without waiting for the
/// page to measure it.
@Composable
private func CassetteFoot(width: CGFloat) {
    Spacer(
        Modifier.empty
            .width(width)
            .height(width * 0.2)
            .drawWithCache { cache in
                // The notch: a lighter slot in the middle, and a darker lip along the top.
                let size = cache.size
                let slot = CGSize(width: size.width * 0.34, height: size.height * 0.5)
                let slotAt = CGPoint(
                    x: (size.width - slot.width) / 2,
                    y: size.height - slot.height,
                )
                let lip = CGSize(width: size.width, height: size.height * 0.12)
                return cache.onDrawBehind { scope in
                    scope.drawRect(cassetteBlack)
                    scope.drawRect(cassetteSlot, topLeft: slotAt, size: slot)
                    scope.drawRect(cassetteLip, size: lip)
                }
            }
    )
}

/// The rental case's printed label, down the spine: the title in bold, and under it `category`
/// small. Plain black sans on white, like a store's printed sticker.
@Composable
private func RentalLabel(
    _ title: String,
    category: String?,
    width: CGFloat,
    modifier: Modifier = .empty,
) {
    let density = LocalDensity.current
    let titleSize = density.toSp(width * (title.count > 16 ? 0.34 : 0.42))
    let lineSize = density.toSp(width * 0.22)
    Box(modifier, contentAlignment: .center) {
        Column(Modifier.empty.sideways(), horizontalAlignment: .start) {
            BasicText(
                title,
                style: TextStyle(
                    color: rentalInk,
                    fontSize: titleSize,
                    fontWeight: .Bold,
                    fontFamily: .SansSerif,
                    lineHeight: titleSize,
                ),
                overflow: .ellipsis,
                maxLines: 1,
            )
            if let category {
                BasicText(
                    category.uppercased(),
                    style: TextStyle(
                        color: rentalInk.copy(alpha: 0.75),
                        fontSize: lineSize,
                        fontFamily: .SansSerif,
                        letterSpacing: .em(0.04),
                        lineHeight: lineSize,
                    ),
                    overflow: .ellipsis,
                    maxLines: 1,
                )
            }
        }
    }
}

/// A barcode across the label: bars of varying thickness, the same for the same `seed` every
/// time (from the title), drawn with drawWithCache on a Spacer.
@Composable
private func Barcode(seed: String, modifier: Modifier = .empty) {
    Spacer(
        modifier.drawWithCache { cache in
            let bars = barcodeBars(seed: seed, height: Double(cache.size.height))
            let width = cache.size.width
            return cache.onDrawBehind { scope in
                for bar in bars {
                    scope.drawRect(
                        rentalInk,
                        topLeft: CGPoint(x: 0, y: CGFloat(bar.top)),
                        size: CGSize(width: width, height: CGFloat(bar.height)),
                    )
                }
            }
        }
    )
}

extension MediaBadge {
    fileprivate var isResolution: Bool { if case .quality = self { true } else { false } }
}

extension Modifier {
    /// Measures its content at its natural width; if that's wider than there's room for, draws it
    /// scaled down (keeping its shape) to fit. One layout pass, no recomposition.
    fileprivate __consuming func shrinkToFitWidth() -> Modifier {
        layout { measurable, constraints in
            let placeable = measurable.measure(
                Constraints(
                    minW: 0,
                    maxW: .infinity,
                    minH: constraints.minH,
                    maxH: constraints.maxH,
                )
            )
            let scale =
                constraints.maxW.isFinite && placeable.width > constraints.maxW
                ? constraints.maxW / placeable.width : 1
            let width = placeable.width * scale
            let height = placeable.height * scale
            return SwiftMultiplatform.layout(width, height) { _ in
                placeable.placeWithLayer(
                    x: (width - placeable.width) / 2,
                    y: (height - placeable.height) / 2,
                ) {
                    $0.scaleX = scale
                    $0.scaleY = scale
                }
            }
        }
    }

    /// Lays its content out on its side: measured as if the box were turned 90°, then drawn turned,
    /// so text and pictures run down the spine (reading top to bottom).
    fileprivate __consuming func sideways() -> Modifier {
        layout { measurable, constraints in
            let placeable = measurable.measure(
                Constraints(
                    minW: constraints.minH,
                    maxW: constraints.maxH,
                    minH: constraints.minW,
                    maxH: constraints.maxW,
                )
            )
            return SwiftMultiplatform.layout(placeable.height, placeable.width) { _ in
                placeable.place(
                    x: (placeable.height - placeable.width) / 2,
                    y: (placeable.width - placeable.height) / 2,
                )
            }
        }
        .rotate(90)
    }
}
