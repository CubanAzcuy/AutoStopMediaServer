import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

/// A tape before it is filled in: the spine's box and colour, and the title down it where
/// `VhsSpine` has it. No pictures, badges, barcode or drawing, and nothing in it is measured: every
/// size comes from `width`. What is around it cuts its corners off.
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
    let room = TitleRoom(look: look, width: width)
    let style = stubStyle(title, look: look, ink: ink, width: width)
    // A rental case's category is a second line, beside the title, which so stands off the middle.
    let aside = look.color == nil && look.category != nil ? width * 0.11 : 0
    Box(
        modifier
            .size(width, width * CGFloat(vhsSpineAspect))
            .background(rgb(look.color ?? rentalPaper))
            .background(cardStock)
            .border(1, Color(0, 0, 0, 0.25), shape: .rounded(width * 0.04)),
        contentAlignment: .center,
    ) {
        BasicText(
            look.color == nil ? title : title.uppercased(),
            modifier: Modifier.empty.offset(x: aside, y: (room.above - room.below) / 2)
                .requiredWidth(max(room.length, width)).rotate(90),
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
