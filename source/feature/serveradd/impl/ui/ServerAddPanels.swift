import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// What the screen makes of each panel: its title, its place among the steps and how one gives way
// to the next.

func serverAddDevice(_ device: DeviceKind) -> ServerAddDevice {
    switch device {
        case .tv: .tv
        case .phone: .phone
        case .desk: .desk
    }
}

/// On TV the remote's Back does it, so a button is only for the panels with nothing else to focus.
func showsBack(_ panel: ServerAddPanel, television: Bool) -> Bool {
    switch panel {
        case .chooseType, .connectedPartly: false
        case .searching, .connecting: true
        case .signInCode(let code): !television || (!code.offersPassword && code.error == nil)
        case .serversFound, .accountServers, .enterAddress, .signInPassword: !television
    }
}

/// The way of signing in that is shown, where there are two.
func signInMethod(_ panel: ServerAddPanel) -> SignInMethod? {
    switch panel {
        case .signInPassword: .password
        case .signInCode(let code): code.offersPassword ? .quickConnect : nil
        default: nil
    }
}

func panelName(_ panel: ServerAddPanel) -> String {
    switch panel {
        case .chooseType: "chooseType"
        case .searching: "searching"
        case .serversFound: "serversFound"
        case .accountServers: "accountServers"
        case .enterAddress: "enterAddress"
        case .connecting: "connecting"
        case .connectedPartly: "connectedPartly"
        case .signInCode: "signInCode"
        case .signInPassword: "signInPassword"
    }
}

/// The step dot that is lit for a panel.
func panelStep(_ panel: ServerAddPanel) -> Int {
    switch panel {
        case .chooseType: 0
        case .searching, .serversFound, .accountServers, .enterAddress, .connecting,
            .connectedPartly:
            1
        case .signInCode, .signInPassword: 2
    }
}

func isSearching(_ panel: ServerAddPanel) -> Bool {
    if case .searching = panel { return true }
    return false
}

/// How far along the steps a panel is: a later one comes in from the right, an earlier one from the
/// left.
private func panelDepth(_ panel: ServerAddPanel) -> Int {
    switch panel {
        case .chooseType: 0
        case .searching, .serversFound, .accountServers: 1
        case .enterAddress: 2
        case .connecting, .connectedPartly: 3
        case .signInCode, .signInPassword: 4
    }
}

/// One step to the next: the old panel slides a little aside and fades while the new one slides in
/// from the side it comes from, and the space they take changes smoothly, so what is under them
/// (Back) glides, not jumps.
func panelTransition(from initial: ServerAddPanel, to target: ServerAddPanel) -> ContentTransform {
    let forward: CGFloat = panelDepth(target) >= panelDepth(initial) ? 1 : -1
    let move = AnimationSpec.tween(durationMillis: 320)
    let enter =
        slideInHorizontally(animationSpec: move, initialOffsetX: { width in forward * width / 5 })
        + fadeIn(animationSpec: .tween(durationMillis: 240, delayMillis: 80))
    let exit =
        slideOutHorizontally(animationSpec: move, targetOffsetX: { width in -forward * width / 5 })
        + fadeOut(animationSpec: .tween(durationMillis: 160))
    return enter.togetherWith(exit)
        .using(SizeTransform(clip: false) { _, _ in .tween(durationMillis: 320) })
}

/// The screen's title, cross-fading when the step changes it.
@Composable
func PanelTitle(
    _ panel: ServerAddPanel,
    contentAlignment: Alignment = .center,
    content: @escaping (String) -> Void,
) {
    AnimatedContent(
        panelTitle(panel),
        transitionSpec: { _ in
            fadeIn(animationSpec: .tween(durationMillis: 240, delayMillis: 80))
                .togetherWith(fadeOut(animationSpec: .tween(durationMillis: 160)))
                .using(SizeTransform(clip: false))
        },
        contentAlignment: contentAlignment,
    ) { _, title in
        content(title)
    }
}

private func panelTitle(_ panel: ServerAddPanel) -> String {
    switch panel {
        case .chooseType: "Setup Server"
        case .searching(let kind, _), .serversFound(let kind, _),
            .accountServers(let kind, _, _, _), .enterAddress(let kind, _, _),
            .connectedPartly(let kind, _, _):
            "Setup \(serverLabel(kind)) Server"
        case .connecting(let kind, _):
            kind.map { "Setup \(serverLabel($0)) Server" } ?? "Setup Server"
        case .signInCode(let code): "Sign in to \(serverLabel(code.kind))"
        case .signInPassword: "Sign in to Jellyfin"
    }
}
