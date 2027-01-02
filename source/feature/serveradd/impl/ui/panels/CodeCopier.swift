import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Copying the sign-in code, where the platform offers it: each platform's folder in `ui` answers
/// `platformCodeCopier()`.
protocol CodeCopier {
    /// Lets the code, shown a box to a character, be selected and copied as the one text `code`.
    func selectable(_ code: String) -> Modifier
    /// Call it from a click or a key. `done` hears false if the code is not on the clipboard.
    func copy(_ code: String, done: @escaping (Bool) -> Void)
}

/// "Copy code", which says for two seconds that it did, or that the code has to be selected by
/// hand.
@Composable
func CopyCodeButton(code: String, copier: any CodeCopier, hazeState: HazeState) {
    let copied = remember { mutableStateOf(Bool?.none) }
    LaunchedEffect(copied.value) { _ in
        guard copied.value == true else { return }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        if !Task.isCancelled { copied.value = nil }
    }
    let label =
        switch copied.value {
            case true?: "Copied"
            case false?: "Couldn't copy: select the code"
            case nil: "Copy code"
        }
    // Says the new label to a screen reader.
    Box(Modifier.empty.semantics { $0.liveRegion = .Polite }) {
        HourGlassButton(
            label,
            hazeState: hazeState,
            onClick: { copier.copy(code) { copied.value = $0 } },
            modifier: panelButton(),
        )
    }
}
