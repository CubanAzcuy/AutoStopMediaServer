import CorePresenter
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// Asks for a PIN over the list. What is typed is drawn as dots and kept only until it is sent.
@Composable
func PinDialog(_ prompt: PinPrompt, send: EventSink<AccountsEvent>) {
    let typed = remember { mutableStateOf("") }
    Dialog(prompt.title, modifier: Modifier.width(44)) {
        Column(spacing: 1) {
            if let message = prompt.message { Text(message, color: .yellow) }
            TextField(
                typed.value,
                onValueChange: { typed.value = $0.filter(\.isNumber) },
                modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                placeholder: "PIN",
                mask: "•",
                onSubmit: {
                    let pin = typed.value
                    typed.value = ""
                    if !pin.isEmpty { send(.pinEntered(pin)) }
                },
            )
        }
    }
    BackHandler {
        typed.value = ""
        send(.pinCancelled)
    }
}
