import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Jellyfin by name and password. Enter in the name goes on to the password, Enter there signs in.
/// `panel.error` is shown under the fields.
@Composable
func SignInPasswordPanel(
    panel: SignInPasswordPanelState,
    hazeState: HazeState,
    onNameChanged: @escaping (String) -> Void,
    onPasswordChanged: @escaping (String) -> Void,
    onSignIn: @escaping () -> Void,
) {
    let nameFocus = remember { FocusRequester() }
    let passwordFocus = remember { FocusRequester() }
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    InitialFocus(nameFocus)
    Column(Modifier.empty.fillMaxWidth(), spacing: 16, horizontalAlignment: .center) {
        HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.fillMaxWidth(), spacing: 12) {
            BasicText(panel.serverName, style: typography.titleMedium.copy(color: ink))
            HourGlassTextField(
                value: panel.name,
                onValueChange: onNameChanged,
                modifier: Modifier.empty.fillMaxWidth().focusRequester(nameFocus),
                label: "Name",
                enabled: !panel.busy,
                keyboardOptions: KeyboardOptions(autoCorrectEnabled: false, imeAction: .next),
                onImeAction: { _ = passwordFocus.requestFocus() },
            )
            HourGlassTextField(
                value: panel.password,
                onValueChange: onPasswordChanged,
                modifier: Modifier.empty.fillMaxWidth().focusRequester(passwordFocus),
                label: "Password",
                errorText: panel.error,
                enabled: !panel.busy,
                visualTransformation: PasswordVisualTransformation(),
                keyboardOptions: KeyboardOptions(keyboardType: .password, imeAction: .go),
                onImeAction: onSignIn,
            )
        }
        SignInButton(busy: panel.busy, hazeState: hazeState, onSignIn: onSignIn)
    }
}

@Composable
private func SignInButton(busy: Bool, hazeState: HazeState, onSignIn: @escaping () -> Void) {
    let modifier = panelButton()
    PlatformButton("Sign in", onClick: onSignIn, modifier: modifier, enabled: !busy, busy: busy) {
        HourGlassButton(
            busy ? "Signing in…" : "Sign in",
            hazeState: hazeState,
            onClick: onSignIn,
            modifier: modifier,
            enabled: !busy,
        )
    }
}
