import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let longText = Array(
    repeating: "A made-up story about a town by the sea, and the people who keep its lamps lit.",
    count: 20,
)
.joined(separator: " ")

@Composable
func CardsAndStatusDemo(onBack: @escaping () -> Void) {
    DemoScreen(.cardsAndStatus, onBack: onBack) { hazeState in
        WindowFacts()
        SampleAvatars()
        ScrollingCard(hazeState: hazeState)
        QrCode("https://media.example/link", size: 160)
        SampleStatus(hazeState: hazeState)
    }
}

/// What the app takes this window and device to be.
@Composable
private func WindowFacts() {
    let size = LocalWindowInfo.current.containerSize
    Readout(
        """
        window \(LocalWindowClass.current) (\(Int(size.width)) wide)  ·  input \
        \(LocalInputStyle.current)  · \u{20}
        """
            + "device \(LocalDeviceKind.current)"
    )
}

@Composable
private func SampleAvatars() {
    let style = LocalAppTypography.current.labelMedium.copy(color: LocalGlassColors.current.onGlass)
    let size: CGFloat = LocalDeviceKind.current == .tv ? 96 : 64
    DemoRow(spacing: 20) {
        for user in gallerySampleUsers {
            key(user) {
                Column(spacing: 8, horizontalAlignment: .center) {
                    Avatar(userId: user, name: user, size: size, onClick: {})
                    BasicText(user, style: style)
                }
            }
        }
    }
}

/// A card of text that the D-pad scrolls.
@Composable
private func ScrollingCard(hazeState: HazeState) {
    let scroll = rememberScrollState()
    let style = LocalAppTypography.current.bodyMedium.copy(color: LocalGlassColors.current.onGlass)
    HourGlassCard(
        hazeState: hazeState,
        modifier: Modifier.empty.widthIn(max: 420).fillMaxWidth().height(160),
    ) {
        Box(Modifier.empty.fillMaxSize().dpadScrollable(scroll)) {
            BasicText(longText, style: style)
        }
    }
}

@Composable
private func SampleStatus(hazeState: HazeState) {
    let message = remember {
        DefaultLoadingPhrases().message(.addServer, accent: .jellyfin, language: .english)
    }
    Column(spacing: 24, horizontalAlignment: .center) {
        Box(Modifier.empty.fillMaxWidth().height(180)) {
            ScreenLoading(message, hazeState: hazeState)
        }
        Box(Modifier.empty.fillMaxWidth().height(120)) {
            ScreenError("The server didn't answer.")
        }
    }
}
