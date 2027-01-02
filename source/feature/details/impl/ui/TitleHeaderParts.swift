import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The top of a title's page, shared by the details page and the age-limited overview: the backdrop,
// title art, a few lines of the description, the buttons, and the whole description.

private let overviewShape = Shape.rounded(8)

/// The backdrop, top right, fading out to the left and the bottom so the text stays readable.
@Composable
func TitleBackdrop(_ url: String?, modifier: Modifier = .empty) {
    RemoteImage(
        url,
        contentDescription: nil,
        modifier: modifier.fillMaxWidth(0.85).fillMaxHeight(0.85).fadeEdges(),
        fill: nil,
    )
}

extension Modifier {
    /// Fades the picture out towards its left and bottom edges (draws it, then cuts it with two
    /// gradients).
    __consuming func fadeEdges() -> Modifier {
        graphicsLayer(compositingStrategy: .offscreen)
            .drawWithCache { cache in
                // The brushes are made once per size, not in every frame.
                let across = Brush.horizontalGradient(colorStops: [
                    ColorStop(0, Color(0, 0, 0, 0)), ColorStop(0.45, Color(0, 0, 0)),
                ])
                let down = Brush.verticalGradient(colorStops: [
                    ColorStop(0.55, Color(0, 0, 0)), ColorStop(1, Color(0, 0, 0, 0)),
                ])
                return cache.onDrawWithContent { scope in
                    scope.drawContent()
                    scope.drawRect(across, blendMode: .dstIn)
                    scope.drawRect(down, blendMode: .dstIn)
                }
            }
    }

    /// Fades the picture out towards its bottom edge only (the phone's backdrop, as wide as the
    /// screen).
    __consuming func fadeBottom() -> Modifier {
        graphicsLayer(compositingStrategy: .offscreen)
            .drawWithCache { cache in
                let down = Brush.verticalGradient(colorStops: [
                    ColorStop(0.45, Color(0, 0, 0)), ColorStop(1, Color(0, 0, 0, 0)),
                ])
                return cache.onDrawWithContent { scope in
                    scope.drawContent()
                    scope.drawRect(down, blendMode: .dstIn)
                }
            }
    }
}

/// The title art, or the title as text when there's none.
@Composable
func TitleArt(_ title: String, _ logoUrl: String?) {
    let tv = LocalDeviceKind.current == .tv
    let logo = rememberRemoteBitmap(logoUrl, width: 640, height: 240)
    let typography = LocalAppTypography.current
    let height: CGFloat = tv ? 120 : 84
    let scroll = LocalTopBarScroll.current
    Box(Modifier.empty.height(height).topBarTitleSource(scroll), contentAlignment: .bottomStart) {
        if let logo {
            Image(
                bitmap: logo,
                contentDescription: title,
                modifier: Modifier.empty.fillMaxHeight().widthIn(max: tv ? 420 : 280),
                alignment: .bottomStart,
                contentScale: .fit,
            )
        } else if logoUrl == nil {
            OnBackgroundText(
                title,
                ink: rememberOnBackgroundColor(),
                style: typography.displayMedium,
                maxLines: 2,
            )
        }
    }
}

/// A few lines of the overview; OK on it opens all of it (`onShowAll`).
@Composable
func TitleDescription(
    _ overview: String,
    onShowAll: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    BasicText(
        overview,
        modifier:
            modifier
            .clip(overviewShape)
            .background(lit ? Color(1, 1, 1, 0.12) : Color(1, 1, 1, 0))
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                onClickLabel: "Show all",
                onClick: onShowAll,
            )
            .padding(horizontal: 6, vertical: 4),
        style: LocalAppTypography.current.bodyLarge.copy(color: onBackgroundColor()),
        overflow: .ellipsis,
        maxLines: 4,
    )
}

/// The buttons, in a row. The first (Play) takes focus when the page appears: after a frame, since
/// the row sits in a lazy list and isn't laid out yet when it's first composed.
@Composable
func ActionButtons(
    _ buttons: [DetailsButton],
    hazeState: HazeState,
    opener: SheetOpener,
    onClick: @escaping (DetailsAction) -> Void,
) {
    let first = remember { FocusRequester() }
    let row = remember { FocusRequester() }
    let ink = LocalGlassColors.current.onGlass
    Row(
        Modifier.empty.focusRequester(row).focusGroup(),
        horizontalArrangement: .spacedBy(12),
        verticalAlignment: .center,
    ) {
        for (index, button) in buttons.enumerated() {
            key(button.action) {
                let spare = remember { FocusRequester() }
                HourGlassCircleButton(
                    label: button.label,
                    hazeState: hazeState,
                    onClick: {
                        opener.opening(row)
                        onClick(button.action)
                    },
                    modifier: Modifier.empty.focusRequester(index == 0 ? first : spare),
                    prominent: button.action == .play,
                ) {
                    DetailsIcon(button, color: ink)
                }
            }
        }
    }
    LaunchedEffect(runOnce) { _ in _ = await first.requestWhenReady() }
}

/// The whole overview, with the title and tagline.
@Composable
func OverviewSheet(_ info: MovieItemInfo, onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss, size: .extraLarge) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let focus = remember { FocusRequester() }
        let scroll = rememberScrollState()
        let height = LocalWindowInfo.current.containerSize.height
        BasicText(info.title, style: typography.headlineSmall.copy(color: ink))
        if let tagline = info.tagline {
            BasicText(tagline, style: typography.titleSmall.copy(color: ink.copy(alpha: 0.8)))
        }
        Spacer(Modifier.empty.height(16))
        // Focusable, so the sheet has somewhere for focus to be; Up and Down scroll a long one.
        Column(
            Modifier.empty.fillMaxWidth().heightIn(max: height * 0.6).focusRequester(focus)
                .dpadScrollable(scroll)
        ) {
            BasicText(info.overview ?? "", style: typography.bodyLarge.copy(color: ink))
        }
        LaunchedEffect(runOnce) { _ in _ = await focus.requestWhenReady() }
    }
}
