import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The browser's clipboard.
private struct PageCodeCopier: CodeCopier {
    let clipboard: Clipboard

    func selectable(_ code: String) -> Modifier { Modifier.empty.copiesAs(code) }

    func copy(_ code: String, done: @escaping (Bool) -> Void) {
        clipboard.setText(code, reply: done)
    }
}

@Composable
func platformCodeCopier() -> (any CodeCopier)? { PageCodeCopier(clipboard: LocalClipboard.current) }

/// A browser's window is often wide and not high: the title and the man on the sofa then stand
/// beside the panel, so the code is in view.
let platformPanelSitsBeside: ((_ width: CGFloat, _ height: CGFloat) -> Bool)? = { width, height in
    width >= 900 && height < 950
}
