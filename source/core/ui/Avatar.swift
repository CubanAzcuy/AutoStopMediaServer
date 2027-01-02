import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The colour behind a user's initial when they have no picture: the same user always gets the same
/// one.
public func avatarColorFor(_ userId: String) -> Color { Color(avatarColorARGB(for: userId)) }

/// A user in a circle: their initial on their colour, and their picture over it (a picture that is
/// missing or fails leaves the initial). With `onClick` it is a button that lifts and gets a white
/// ring on focus, hover and press.
@Composable
public func Avatar(
    userId: String,
    name: String,
    modifier: Modifier = .empty,
    imageUrl: String? = nil,
    size: CGFloat = 96,
    onClick: (() -> Void)? = nil,
) {
    let source = remember { MutableInteractionSource() }
    let lit = onClick != nil && isLit(source)
    let lift = animateFloatState(lit ? 1.06 : 1)
    let opener = sheetOpenerModifier()
    let resting =
        modifier
        .then(opener)
        .size(size)
        .graphicsLayer {
            $0.scaleX = CGFloat(lift.value)
            $0.scaleY = CGFloat(lift.value)
        }
        .clip(.circle)
    let clickable = avatarButton(resting, source: source, name: name, onClick: onClick)
    Box(
        clickable.background(avatarColorFor(userId), shape: .circle)
            .border(lit ? 3 : 1, Color(1, 1, 1, lit ? 0.9 : 0.25), shape: .circle),
        contentAlignment: .center,
    ) {
        BasicText(
            String(name.prefix(1)).uppercased(),
            style: LocalAppTypography.current.headlineMedium.copy(color: Color(1, 1, 1)),
        )
        if let imageUrl {
            RemoteImage(
                imageUrl,
                contentDescription: name,
                modifier: Modifier.empty.fillMaxSize().clip(.circle),
                fill: nil,
            )
        }
    }
}

private func avatarButton(
    _ resting: Modifier,
    source: MutableInteractionSource,
    name: String,
    onClick: (() -> Void)?,
) -> Modifier {
    guard let onClick else { return resting }
    return resting.clickable(
        interactionSource: source,
        indication: pressIndication(),
        onClickLabel: name,
        role: .button,
        onClick: onClick,
    )
}
