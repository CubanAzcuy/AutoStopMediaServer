import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Choose type, find the server, sign in.
let serverAddSteps = 3

/// The screen's title, cross-fading when the step changes it.
@Composable
func PanelTitle(_ panel: ServerAddPanel, contentAlignment: Alignment = .center, content: @escaping (String) -> Void) {
    AnimatedContent(panelTitle(panel),
                    transitionSpec: { _ in fadeIn(animationSpec: .tween(durationMillis: 240, delayMillis: 80))
                        .togetherWith(fadeOut(animationSpec: .tween(durationMillis: 160))).using(SizeTransform(clip: false)) },
                    contentAlignment: contentAlignment) { _, title in
        content(title)
    }
}

private func panelTitle(_ panel: ServerAddPanel) -> String {
    switch panel {
    case .chooseType: "Setup Server"
    case .searching(let kind, _), .serversFound(let kind, _), .accountServers(let kind, _, _, _), .enterAddress(let kind, _, _),
         .connectedPartly(let kind, _, _): "Setup \(serverLabel(kind)) Server"
    case .connecting(let kind, _): kind.map { "Setup \(serverLabel($0)) Server" } ?? "Setup Server"
    case .signInCode(let code): "Sign in to \(serverLabel(code.kind))"
    case .signInPassword: "Sign in to Jellyfin"
    }
}

/// The step dot that is lit for a panel.
func panelStep(_ panel: ServerAddPanel) -> Int {
    switch panel {
    case .chooseType: 0
    case .searching, .serversFound, .accountServers, .enterAddress, .connecting, .connectedPartly: 1
    case .signInCode, .signInPassword: 2
    }
}
