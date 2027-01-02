import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The browser: the app's own controls everywhere, as on Linux. The signatures of
// `apple/PlatformControls.swift`.

@Composable
func PlatformSheet(
    onDismiss: @escaping () -> Void,
    spacing: CGFloat,
    content: @escaping () -> Void,
    own: () -> Void,
) {
    own()
}

@Composable
func PlatformAlert(
    title: String,
    message: String,
    cancel: PlatformChoice,
    confirm: PlatformChoice?,
    own: () -> Void,
) {
    own()
}

@Composable
public func PlatformSheetRows(_ choices: [PlatformChoice], own: () -> Void) {
    own()
}

@Composable
func PlatformTextField(
    value: String,
    onValueChange: @escaping (String) -> Void,
    label: String?,
    placeholder: String?,
    supportingText: String?,
    errorText: String?,
    enabled: Bool,
    secure: Bool,
    keyboardOptions: KeyboardOptions,
    modifier: Modifier = .empty,
    onImeAction: (() -> Void)?,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
func PlatformSearchField(
    query: String,
    onQueryChange: @escaping (String) -> Void,
    onSubmit: @escaping (String) -> Void,
    modifier: Modifier = .empty,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
public func PlatformSegmented(
    _ labels: [String],
    selected: Int,
    onSelect: @escaping (Int) -> Void,
    modifier: Modifier = .empty,
    requestInitialFocus: Bool = false,
    inTray: Bool = false,
    own: (Modifier) -> Void,
) {
    own(modifier)
}

@Composable
public func PlatformButton(
    _ label: String,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    enabled: Bool = true,
    busy: Bool = false,
    prominent: Bool = true,
    own: () -> Void,
) {
    own()
}

/// Here a click or a tap on Search is to type in it: the caret is there at once.
let openingSearchStartsTyping = true
