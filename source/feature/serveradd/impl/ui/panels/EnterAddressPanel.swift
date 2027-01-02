import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Typing the server's address; `error` is why the last try failed, if it did.
@Composable
func EnterAddressPanel(
    address: String,
    error: String?,
    hazeState: HazeState,
    onAddressChanged: @escaping (String) -> Void,
    onConnect: @escaping () -> Void,
) {
    let field = remember { FocusRequester() }
    InitialFocus(field)
    Column(Modifier.empty.fillMaxWidth(), spacing: 16, horizontalAlignment: .center) {
        HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth()) {
            HourGlassTextField(
                value: address,
                onValueChange: onAddressChanged,
                modifier: Modifier.empty.fillMaxWidth().focusRequester(field),
                label: "Server address",
                placeholder: "http://192.168.1.20:8096",
                supportingText: "Include the port",
                errorText: error,
                keyboardOptions: KeyboardOptions(keyboardType: .uri, imeAction: .go),
                onImeAction: onConnect,
            )
        }
        let modifier = panelButton()
        PlatformButton("Confirm", onClick: onConnect, modifier: modifier) {
            HourGlassButton(
                "Confirm",
                hazeState: hazeState,
                onClick: onConnect,
                modifier: modifier,
            )
        }
    }
}
