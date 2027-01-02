import SwiftMultiplatform

private struct DesktopTextCopier: TextCopier {
    let clipboard: ClipboardManager

    func copy(_ text: String, done: @escaping (Bool) -> Void) {
        clipboard.setText(text)
        done(true)
    }
}

@Composable
func platformTextCopier() -> (any TextCopier)? {
    DesktopTextCopier(clipboard: LocalClipboardManager.current)
}
