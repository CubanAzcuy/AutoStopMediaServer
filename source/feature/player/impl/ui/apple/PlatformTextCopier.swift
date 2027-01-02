import SwiftMultiplatform

#if targetEnvironment(macCatalyst) || os(macOS)
private struct MacTextCopier: TextCopier {
    let clipboard: ClipboardManager

    func copy(_ text: String, done: @escaping (Bool) -> Void) {
        clipboard.setText(text)
        done(true)
    }
}

@Composable
func platformTextCopier() -> (any TextCopier)? {
    MacTextCopier(clipboard: LocalClipboardManager.current)
}
#else
/// No copy button on iPhone, iPad and Apple TV.
@Composable
func platformTextCopier() -> (any TextCopier)? { nil }
#endif
