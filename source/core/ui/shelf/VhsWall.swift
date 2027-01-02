import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A whole A–Z collection (Movies, Shows): the `VhsGrid` of `items`, with the `LetterRail` on its
/// right. A letter jumps straight to where it starts in `letters` (no animation). `topInset` and
/// `bottomInset`: what the bars cover, which the tapes scroll behind. The rail is left out of a
/// window too low to hold all its letters.
@Composable
public func VhsWall(
    _ items: [ShelfCard],
    letters: LetterIndex,
    onClick: @escaping (ShelfCard) -> Void,
    modifier: Modifier = .empty,
    topInset: CGFloat = 0,
    bottomInset: CGFloat = 0,
    jumpIndex: Int? = nil,
    jumpNumber: Int = 0,
) {
    let side = screenSidePadding()
    let gridState = rememberLazyGridState()
    let rail =
        !letters.isEmpty
        && vhsRailFits(
            windowHeight: Double(LocalWindowInfo.current.containerSize.height),
            top: Double(topInset),
            bottomInset: Double(bottomInset),
        )
    let padding = EdgeInsets(
        left: side,
        top: topInset + 16,
        right: rail ? CGFloat(vhsRailGap) : side,
        bottom: bottomInset + 48,
    )
    // Too low for every letter: the thin rail with its bubble, dragged or clicked.
    let thinRail = !rail && !letters.isEmpty
    Box(modifier) {
        Row(Modifier.empty.fillMaxSize()) {
            VhsGrid(
                items,
                onClick: onClick,
                modifier: Modifier.empty.weight(1).fillMaxHeight(),
                contentPadding: thinRail
                    ? EdgeInsets(
                        left: side,
                        top: topInset + 16,
                        right: thumbRailWidth + 10,
                        bottom: bottomInset + 48,
                    ) : padding,
                state: gridState,
                jumpIndex: jumpIndex,
                jumpNumber: jumpNumber,
            )
            if rail {
                // `letters` counts every item; the grid shows each title once, as the presenter
                // already sends them.
                LetterRail(
                    letters,
                    onJump: { index in
                        gridState.scrollToItem(items.prefix(index).map { $0 }.oncePerTitle().count)
                    },
                    modifier: Modifier.empty.padding(
                        top: topInset,
                        end: CGFloat(vhsRailEndGap),
                        bottom: bottomInset,
                    ),
                )
            }
        }
        if thinRail {
            ThumbLetterRail(
                letters,
                onJump: { index in
                    gridState.scrollToItem(items.prefix(index).map { $0 }.oncePerTitle().count)
                },
                modifier: Modifier.empty.align(.centerEnd)
                    .padding(top: topInset, bottom: bottomInset),
            )
        }
    }
}
