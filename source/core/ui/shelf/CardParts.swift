import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// What the cards of the shelves and grids share: the picture that takes focus and clicks, and what
// is drawn on it.

let posterShape = Shape.rounded(8)

/// A grid's poster is rounder than a shelf's.
let gridPosterShape = Shape.rounded(10)

/// How faint a card that can't play now is (it still opens, to say why).
private let unavailableAlpha: CGFloat = 0.3

/// The background follows a lit or pressed card. A composable of its own: a press redraws only
/// this, never the card under the finger.
@Composable
func FollowsInBackdrop(id: String, imageUrl: String?, source: MutableInteractionSource) {
    _ = Modifier.empty.showsInBackdrop(id: id, imageUrl: imageUrl, source: source)
}

/// A picture in `shape` that is a button: it grows a little and gets a solid white edge on focus
/// and hover (none at rest), and shows a press.
@Composable
func CardSurface(
    source: MutableInteractionSource,
    modifier: Modifier = .empty,
    shape: Shape,
    label: String,
    onClick: @escaping () -> Void,
    liftedScale: Float = 1.05,
    available: Bool = true,
    content: @escaping () -> Void,
) {
    let lit = isLit(source)
    let lift = animateFloatState(lit ? liftedScale : 1)
    Box(
        modifier
            .graphicsLayer {
                $0.scaleX = CGFloat(lift.value)
                $0.scaleY = CGFloat(lift.value)
                $0.alpha = available ? 1 : unavailableAlpha
            }
            .clip(shape)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                onClickLabel: label,
                role: .button,
                onClick: onClick,
            )
            .border(3, Color(1, 1, 1, lit ? 1 : 0), shape: shape)
    ) {
        content()
    }
}

/// How much has been watched, along the picture's bottom. Fill the picture with it.
@Composable
func ProgressStrip(_ progress: Double) {
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .bottomStart) {
        Box(
            Modifier.empty.fillMaxWidth().padding(6).height(4).clip(.rounded(2))
                .background(Color(0, 0, 0, 0.6))
        ) {
            Box(
                Modifier.empty.fillMaxWidth(CGFloat(progress)).fillMaxHeight()
                    .background(Color(1, 1, 1))
            )
        }
    }
}

/// A tick in a dark circle, in the picture's top corner: watched. Fill the picture with it.
@Composable
func WatchedMark() {
    Box(Modifier.empty.fillMaxSize().padding(6), contentAlignment: .topEnd) {
        Canvas(
            Modifier.empty.size(20).background(Color(0, 0, 0, 0.7), in: .circle),
            contentDescription: "Watched",
        ) { scope in
            let width = scope.size.width
            let height = scope.size.height
            scope.drawLine(
                Color(1, 1, 1),
                start: CGPoint(x: width * 0.28, y: height * 0.52),
                end: CGPoint(x: width * 0.44, y: height * 0.68),
                strokeWidth: 2,
                cap: .round,
            )
            scope.drawLine(
                Color(1, 1, 1),
                start: CGPoint(x: width * 0.44, y: height * 0.68),
                end: CGPoint(x: width * 0.74, y: height * 0.34),
                strokeWidth: 2,
                cap: .round,
            )
        }
    }
}

/// The title in the buttons font, the subtitle in the metadata font.
/// `shown` false: it keeps its room and is not seen.
@Composable
func Caption(_ title: String, _ subtitle: String?, ink: MutableState<Color>, shown: Bool = true) {
    let typography = LocalAppTypography.current
    OnBackgroundText(
        title,
        ink: ink,
        style: typography.labelLarge,
        alpha: shown ? 1 : 0,
        maxLines: 1,
    )
    if let subtitle {
        OnBackgroundText(
            subtitle,
            ink: ink,
            style: typography.bodySmall,
            alpha: shown ? 0.75 : 0,
            maxLines: 1,
        )
    }
}
