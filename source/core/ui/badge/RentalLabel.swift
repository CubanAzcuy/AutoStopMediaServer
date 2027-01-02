import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

// The rental shop's label on a tape's spine.

/// The rental case's printed label, down the spine: the title in bold, and under it `category`
/// small. Plain black sans on white, like a store's printed sticker.
@Composable
func RentalLabel(
    _ title: String,
    category: String?,
    width: CGFloat,
    length: CGFloat,
    modifier: Modifier = .empty,
) {
    let density = LocalDensity.current
    let titleSize = density.toSp(width * (title.count > 16 ? 0.34 : 0.42))
    let lineSize = density.toSp(width * 0.22)
    Box(modifier, contentAlignment: .center) {
        Box(Modifier.empty.sideways(length, across: width), contentAlignment: .center) {
            Column(horizontalAlignment: .start) {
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
}

/// A barcode across the label: bars of varying thickness, the same for the same `seed` every
/// time (from the title), drawn with drawWithCache on a Spacer.
@Composable
func Barcode(seed: String, modifier: Modifier = .empty) {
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
