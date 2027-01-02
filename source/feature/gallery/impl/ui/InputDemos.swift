import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// What the tab tray demo has been set to.
private struct TrayDemoState: Equatable {
    var selected = 0
    var lastSearch = ""
}

@Composable
func TabTrayDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(TrayDemoState()) }
    let tray = rememberTabTrayState()
    let tabs = (0..<(LocalLayoutStyle.current == .phone ? 3 : 5))
        .map {
            Toggle(label: "Tab \($0 + 1)", key: $0, selected: $0 == state.value.selected)
        }
    BackHandler(enabled: tray.isSearchActive) { tray.closeSearch() }
    DemoScreen(.tabTray, onBack: onBack) { hazeState in
        TabTray(
            tabs,
            onTabSelected: { state.value.selected = $0.key },
            hazeState: hazeState,
            state: tray,
            onSearch: { state.value.lastSearch = $0 },
        )
        Column(spacing: 4, horizontalAlignment: .center) {
            Readout("Selected: Tab \(state.value.selected + 1)")
            Readout("Search open: \(tray.isSearchActive)   query: \"\(tray.query)\"")
            Readout("Last submitted: \"\(state.value.lastSearch)\"")
        }
        DemoRow {
            HourGlassButton("Open search", hazeState: hazeState, onClick: { tray.openSearch() })
            HourGlassButton("Close search", hazeState: hazeState, onClick: { tray.closeSearch() })
        }
    }
}

/// What the search field demo has been set to.
private struct SearchDemoState: Equatable {
    var query = ""
    var submitted = ""
    /// The listening glow, forced on to look at the animation: there is no speech input here.
    var listening = false
}

@Composable
func SearchFieldDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(SearchDemoState()) }
    DemoScreen(.searchField, onBack: onBack) { hazeState in
        HourGlassSearchField(
            hazeState: hazeState,
            query: state.value.query,
            onQueryChange: { state.value.query = $0 },
            onVoiceClick: { state.value.listening.toggle() },
            onSubmit: { state.value.submitted = $0 },
            listening: state.value.listening,
        )
        Readout(
            """
            Query: \"\(state.value.query)\"   submitted: \"\(state.value.submitted)\"   \
            listening: \(state.value.listening)
            """
        )
        HourGlassButton(
            "Toggle red glow",
            hazeState: hazeState,
            onClick: { state.value.listening.toggle() },
        )
    }
}

/// What has been typed in the fields.
private struct TextFieldDemoState: DemoState {
    var address = ""
    var password = ""
    var pin = "12"
    var submitted = "Nothing submitted yet"
}

/// The address and the password, each saying what it was submitted with.
@Composable
private func SignInFields(
    fields: TextFieldDemoState,
    update: @escaping Update<TextFieldDemoState>,
) {
    Column(spacing: 20) {
        HourGlassTextField(
            value: fields.address,
            onValueChange: { text in update { $0.with { next in next.address = text } } },
            modifier: Modifier.empty.fillMaxWidth(),
            label: "Server address",
            placeholder: "http://media.example:8096",
            supportingText: "Include the port, e.g. 8096 for Jellyfin",
            keyboardOptions: KeyboardOptions(keyboardType: .uri, imeAction: .next),
            onImeAction: {
                update { $0.with { next in next.submitted = "Address: \(next.address)" } }
            },
        )
        HourGlassTextField(
            value: fields.password,
            onValueChange: { text in update { $0.with { next in next.password = text } } },
            modifier: Modifier.empty.fillMaxWidth(),
            label: "Password",
            placeholder: "Password",
            visualTransformation: PasswordVisualTransformation(),
            keyboardOptions: KeyboardOptions(keyboardType: .password, imeAction: .done),
            onImeAction: {
                update {
                    $0.with { next in next.submitted = "Password: \(next.password.count) characters"
                    }
                }
            },
        )
    }
}

@Composable
func TextFieldDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(TextFieldDemoState()) }
    let fields = state.value
    DemoScreen(.textField, onBack: onBack) { hazeState in
        // The fields sit in a glass card, the way a sign-in panel would use them.
        HourGlassCard(
            hazeState: hazeState,
            modifier: Modifier.empty.widthIn(max: 520).fillMaxWidth(),
        ) {
            SignInFields(fields: fields, update: { change in state.value = change(state.value) })
            HourGlassTextField(
                value: fields.pin,
                onValueChange: { state.value.pin = galleryPinDigits($0) },
                modifier: Modifier.empty.fillMaxWidth(),
                label: "PIN",
                errorText: galleryPinError(fields.pin),
                visualTransformation: PasswordVisualTransformation(),
                keyboardOptions: KeyboardOptions(keyboardType: .numberPassword, imeAction: .done),
            )
            HourGlassTextField(
                value: "Can't edit this",
                onValueChange: { _ in },
                modifier: Modifier.empty.fillMaxWidth(),
                label: "Disabled",
                enabled: false,
            )
            Readout(fields.submitted)
        }
    }
}
