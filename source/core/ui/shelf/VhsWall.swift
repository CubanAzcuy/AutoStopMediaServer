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
    let rail = !letters.isEmpty && railFits(top: topInset, bottom: bottomInset)
    // Too low for every letter: the thin rail with its bubble, dragged or clicked.
    let thinRail = !rail && !letters.isEmpty
    // `letters` counts every item; the grid shows each title once, as the presenter already sends
    // them.
    let jump: (Int) -> Void = { index in
        gridState.scrollToItem(items.prefix(index).map { $0 }.oncePerTitle().count)
    }
    Box(modifier) {
        Row(Modifier.empty.fillMaxSize()) {
            VhsGrid(
                items,
                onClick: onClick,
                modifier: Modifier.empty.weight(1).fillMaxHeight(),
                contentPadding: EdgeInsets(
                    left: side,
                    top: topInset + 16,
                    right: rail ? CGFloat(vhsRailGap) : thinRail ? thumbRailWidth + 10 : side,
                    bottom: bottomInset + 48,
                ),
                state: gridState,
                jumpIndex: jumpIndex,
                jumpNumber: jumpNumber,
            )
            if rail {
                SideRail(letters, onJump: jump, top: topInset, bottom: bottomInset)
            }
        }
        if thinRail {
            ThumbLetterRail(
                letters,
                onJump: jump,
                modifier: Modifier.empty.align(.centerEnd)
                    .padding(top: topInset, bottom: bottomInset),
            )
        }
    }
}

/// Whether the window is tall enough for every letter between the bars.
@Composable
private func railFits(top: CGFloat, bottom: CGFloat) -> Bool {
    vhsRailFits(
        windowHeight: Double(LocalWindowInfo.current.containerSize.height),
        top: Double(top),
        bottomInset: Double(bottom),
    )
}

/// The rail with every letter, clear of the bars.
@Composable
private func SideRail(
    _ letters: LetterIndex,
    onJump: @escaping (Int) -> Void,
    top: CGFloat,
    bottom: CGFloat,
) {
    LetterRail(
        letters,
        onJump: onJump,
        modifier: Modifier.empty.padding(top: top, end: CGFloat(vhsRailEndGap), bottom: bottom),
    )
}
