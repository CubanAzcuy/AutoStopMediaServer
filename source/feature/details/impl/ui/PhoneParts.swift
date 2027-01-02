import CoreStorageApi
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The phone's title page, made of the same parts as the TV's: the backdrop across the top with the
// title art on it, the facts, Play as wide as the screen with the other buttons under it, then the
// description. It scrolls under a glass bar with a back button.

/// The backdrop's height, as a part of the screen's width.
private let backdropShare: CGFloat = 0.68

/// The backdrop across the top, fading out downwards, with the title art on its foot.
@Composable
func PhoneTitle(_ info: MovieItemInfo) {
    let width = LocalWindowInfo.current.containerSize.width
    let top = WindowInsets.statusBars.asPaddingValues().top
    let side = screenSidePadding()
    Box(
        Modifier.empty.fillMaxWidth().height(width * backdropShare + top),
        contentAlignment: .bottomStart,
    ) {
        // A point short of the fade's foot, where nothing is left of it anyway: the box's last row
        // of pixels escapes the fade and showed as a dark line.
        RemoteImage(
            info.backdropUrl,
            contentDescription: nil,
            modifier: Modifier.empty.fillMaxSize().fadeBottom().padding(bottom: 1),
            fill: nil,
        )
        Box(Modifier.empty.padding(horizontal: side)) { TitleArt(info.title, info.logoUrl) }
    }
}

/// Play across the screen, then the other buttons with their names under them.
@Composable
func PhoneButtons(
    _ buttons: [DetailsButton],
    hazeState: HazeState,
    onClick: @escaping (DetailsAction) -> Void,
) {
    let ink = LocalGlassColors.current.onGlass
    let style = LocalAppTypography.current.labelSmall.copy(
        color: onBackgroundColor(),
        textAlign: .center,
    )
    let play = buttons.first { $0.action == .play }
    let others = buttons.filter { $0.action != .play }
    Column(Modifier.empty.fillMaxWidth(), spacing: 14) {
        if let play {
            HourGlassButton(
                play.label,
                hazeState: hazeState,
                onClick: { onClick(play.action) },
                modifier: Modifier.empty.fillMaxWidth(),
                prominent: true,
                icon: { DetailsIcon(play, color: ink) },
            )
        }
        // As wide as their names are, spread across: five of them don't fit in equal parts.
        Row(Modifier.empty.fillMaxWidth(), horizontalArrangement: .spaceBetween) {
            for button in others {
                key(button.action) {
                    Column(spacing: 4, horizontalAlignment: .center) {
                        HourGlassCircleButton(
                            label: "",
                            hazeState: hazeState,
                            onClick: { onClick(button.action) },
                            modifier: Modifier.empty.semantics {
                                $0.contentDescription = button.label
                            },
                        ) {
                            DetailsIcon(button, color: ink)
                        }
                        BasicText(
                            phoneLabel(button),
                            style: style,
                            overflow: .ellipsis,
                            maxLines: 1,
                        )
                    }
                }
            }
        }
    }
}

/// A button's name under its small icon, short enough for a fifth of a phone (the icon shows
/// whether it's set).
private func phoneLabel(_ button: DetailsButton) -> String {
    switch button.action {
        case .watched: "Watched"
        case .favorite: "Favourite"
        case .mediaInfo: "Info"
        default: button.label
    }
}

/// The phone's bar over the page: only the back button.
@Composable
func PhoneBackBar(hazeState: HazeState, onBack: @escaping () -> Void, modifier: Modifier = .empty) {
    let ink = LocalGlassColors.current.onGlass
    GlassTopBar(
        "",
        hazeState: hazeState,
        modifier: modifier,
        start: {
            // On a Mac the round button of a wide window.
            if windowButtonsLine() != nil {
                GlassBackButton(hazeState: hazeState, onClick: onBack)
            } else {
                HourGlassCircleButton(
                    label: "",
                    hazeState: hazeState,
                    onClick: onBack,
                    modifier: Modifier.empty.semantics { $0.contentDescription = "Back" },
                ) {
                    BackIcon(color: ink)
                }
            }
        },
    )
}
