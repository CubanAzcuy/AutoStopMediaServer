import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// One card of a shelf, with its caption under it where there is no remote.
@Composable
func ShelfItem(
    _ item: ShelfCard,
    kind: ShelfKind,
    size: CardSize,
    ink: ReadState<Color>,
    spot: ShelfSpot,
    index: Int,
    isReturn: Bool,
    changesBackdrop: Bool,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let spare = remember { FocusRequester() }
    let lit = isLit(source)
    // In the TV style a focused poster widens to 16:9 at the row's height, its title on glass, as a
    // small spotlight.
    let widens = LocalLayoutStyle.current == .tv && kind == .poster
    let expanded = widens && lit
    let width = expanded ? size.height * 16 / 9 : size.width
    let picture = kind == .wide || expanded ? item.widePicture : item.posterUrl
    let glass = rememberCardGlass(item, expanded: expanded)
    if changesBackdrop { CardBackdrop(item, source: source) }
    Column(Modifier.empty.width(CGFloat(width)), spacing: 6) {
        CardSurface(
            source: source,
            shape: posterShape,
            label: item.title,
            onClick: onClick,
            modifier: Modifier.empty.size(CGFloat(width), CGFloat(size.height))
                .cardFocus(
                    spot,
                    id: item.id,
                    index: index,
                    requester: isReturn ? spot.requester : spare,
                ),
            available: item.available,
        ) {
            ShelfPicture(
                item,
                picture: picture,
                expanded: expanded,
                width: CGFloat(width),
                glass: glass,
            )
        }
        if LocalDeviceKind.current != .tv || kind == .wide {
            // The widened card says its title on the picture.
            Caption(item.title, item.subtitle, ink: ink, shown: !expanded)
        }
    }
}

/// What a widened poster shows over its picture: its badges in the top corner, and its title on a
/// glass panel in the display font, as wide as the title up to 70% of the card.
@Composable
private func FocusedPanel(_ item: ShelfCard, cardHaze: HazeState, width: CGFloat) {
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    let display = typography.displaySmall.copy(
        color: colors.onGlass,
        fontSize: .sp(typography.bodySmall.fontSize.value + 3),
        lineHeight: .sp(typography.bodySmall.lineHeight.value + 3),
    )
    Box(Modifier.empty.fillMaxSize()) {
        // Left of the watched mark, and above the progress strip.
        Box(
            Modifier.empty.fillMaxSize().padding(top: 6, end: item.watched ? 32 : 6),
            contentAlignment: .topEnd,
        ) {
            MediaBadgeRow(item.badges, height: 14)
        }
        Box(
            Modifier.empty.fillMaxSize()
                .padding(start: 6, bottom: item.shownProgress == nil ? 6 : 14),
            contentAlignment: .bottomStart,
        ) {
            HourGlassCard(
                hazeState: cardHaze,
                modifier: Modifier.empty.widthIn(max: width * 0.7),
                contentPadding: 6,
                blurRadius: 8,
                shape: focusedPanelShape,
                tint: colors.shade(0.4),
            ) {
                BasicText(item.title, style: display, overflow: .ellipsis, maxLines: 1)
            }
        }
    }
}

/// Its own glass, like a spotlight card's: it blurs this card's picture.
@Composable
private func rememberCardGlass(_ item: ShelfCard, expanded: Bool) -> CardGlass {
    let haze = remember { HazeState() }
    let frame = rememberGlassFrame()
    let picture = rememberRemoteBitmap(
        expanded && !liveGlassSupported ? item.widePicture : nil,
        width: 320,
        height: 180,
        forGlass: true,
    )
    return CardGlass(haze: haze, frame: frame, picture: picture)
}

@Composable
private func CardBackdrop(_ item: ShelfCard, source: MutableInteractionSource) {
    FollowsInBackdrop(id: item.id, imageUrl: item.posterUrl ?? item.widePicture, source: source)
}

/// A card's own glass: what it blurs, and where.
private struct CardGlass {
    let haze: HazeState
    let frame: GlassFrame
    let picture: ImageBitmap?
}

/// A shelf card's picture and what lies on it.
@Composable
private func ShelfPicture(
    _ item: ShelfCard,
    picture: String?,
    expanded: Bool,
    width: CGFloat,
    glass: CardGlass,
) {
    RemoteImage(
        picture,
        contentDescription: item.title,
        modifier: Modifier.empty.fillMaxSize().glassSource(glass.haze).cardGlassFrame(glass.frame),
    )
    if let progress = item.shownProgress { ProgressStrip(progress) }
    if item.watched { WatchedMark() }
    if expanded {
        ProvideGlassBackground(glass.picture, frame: glass.frame) {
            FocusedPanel(item, cardHaze: glass.haze, width: width)
        }
    } else if picture == nil && LocalDeviceKind.current == .tv {
        // No picture and no caption: the title stands in.
        BasicText(
            item.title,
            modifier: Modifier.empty.padding(6),
            style: LocalAppTypography.current.bodySmall.copy(color: Color(1, 1, 1)),
            overflow: .ellipsis,
            maxLines: 3,
        )
    }
}
