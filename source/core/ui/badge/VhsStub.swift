import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

/// A tape before it is filled in: the spine's box and colour, and the title down it where
/// `VhsSpine` has it. No pictures, badges, barcode or drawing, and nothing in it is measured: every
/// size comes from `width`.
@Composable
public func VhsStub(
    _ title: String,
    look: SpineLook,
    width: CGFloat,
    modifier: Modifier = .empty,
) {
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
    let style = stubStyle(title, look: look, ink: ink, width: width)
    // A rental case's category is a second line, beside the title, which so stands off the middle.
    let aside = look.color == nil && look.category != nil ? width * 0.11 : 0
    Box(
        modifier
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

/// Each case's lettering as the whole tape has it (`RentalLabel`, `WrittenTitle`), so that nothing
/// moves when it fills in.
@Composable
private func stubStyle(_ title: String, look: SpineLook, ink: Color, width: CGFloat) -> TextStyle {
    let rental = look.color == nil
    let size = LocalDensity.current.toSp(
        width * (rental ? (title.count > 16 ? 0.34 : 0.42) : (title.count > 14 ? 0.42 : 0.56))
    )
    return rental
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
}
