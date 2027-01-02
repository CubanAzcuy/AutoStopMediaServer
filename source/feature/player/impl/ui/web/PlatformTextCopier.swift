import SwiftMultiplatform

private struct PageTextCopier: TextCopier {
    let clipboard: Clipboard

    func copy(_ text: String, done: @escaping (Bool) -> Void) {
        clipboard.setText(text, reply: done)
    }
}

@Composable
func platformTextCopier() -> (any TextCopier)? { PageTextCopier(clipboard: LocalClipboard.current) }
