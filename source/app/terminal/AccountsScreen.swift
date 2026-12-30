import CoreNavigation
import CorePresenter
import FeatureAccountsImpl
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The id of the last row: adding a server.
private let addServerRow = "add-server"

/// The saved accounts: pick one to sign in, with its PIN when it has one. Child and timed profiles are listed and refused: until the terminal
/// controls what plays, their limits would not hold here.
@Composable
func AccountsScreen(_ parts: HourGlassParts, navigator: any Navigator, canLeave: Bool) {
    let screen = rememberPresenter(parts.accounts).present(navigator: navigator)
    let state = screen.state
    let send = screen.eventSink
    let rows = state.rows
    let choices = rows.map(choiceOf) + [Choice(id: addServerRow, label: "Add a server")]
    let asksPin = state.pinPrompt != nil

    // A timed profile is never signed in here, so there is no time to pick: should the presenter ask, the answer is no.
    LaunchedEffect(state.timePicker != nil) { _ in
        if state.timePicker != nil {
            send(.pinCancelled)
            parts.notices.show(timedProfilesRefused)
        }
    }

    Column(Modifier.fillMaxSize()) {
        Panel("Accounts", modifier: Modifier.weight(1).fillMaxWidth()) {
            Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
                if let notice = state.notice { Text(notice, color: .yellow) }
                if state.loadingMessage != nil {
                    Row(spacing: 1) {
                        Spinner()
                        Text("Reading the saved accounts…", style: .dim)
                    }
                } else if !asksPin {
                    Text("Who is watching?")
                    ChoiceList(choices, modifier: Modifier.weight(1), onPicked: { index in
                        guard index < rows.count else {
                            send(.addServerClicked)
                            return
                        }
                        let row = rows[index]
                        if row.subAccount != nil {
                            parts.notices.show(timedProfilesRefused)
                        } else {
                            send(.accountClicked(baseUrl: row.baseUrl, userId: row.user?.userId, subAccountId: nil))
                        }
                    })
                }
            }
        }
        StatusLine(parts.notices, keys: asksPin ? "enter sign in · esc cancel" : "↑↓ choose · enter sign in · " + (canLeave ? "esc back" : "esc esc quit"))
    }
    if !canLeave { QuitsOnSecondEscape(parts.notices) }
    BackHandler(enabled: canLeave) { send(.backPressed) }
    if let prompt = state.pinPrompt { PinDialog(prompt, send: send) }
}

private func choiceOf(_ row: AccountRow) -> Choice {
    let server = "\(row.serverName) · \(nameOf(row.kind))"
    guard let user = row.user else { return Choice(id: row.baseUrl, label: "Sign in to \(row.serverName)", detail: nameOf(row.kind)) }
    if let sub = row.subAccount {
        return Choice(id: "\(row.baseUrl) \(user.userId) \(sub.id)", label: "   \(sub.name)", detail: "\(sub.ageLabel) · not in the terminal yet")
    }
    let marks = [row.signedIn ? "signed in" : nil, row.locked ? "PIN" : nil].compactMap { $0 }
    return Choice(id: "\(row.baseUrl) \(user.userId)", label: user.name, detail: ([server] + marks).joined(separator: " · "))
}

/// Asks for a PIN over the list. What is typed is drawn as dots and kept only until it is sent.
@Composable
private func PinDialog(_ prompt: PinPrompt, send: EventSink<AccountsEvent>) {
    let typed = remember { mutableStateOf("") }
    Dialog(prompt.title, modifier: Modifier.width(44)) {
        Column(spacing: 1) {
            if let message = prompt.message { Text(message, color: .yellow) }
            TextField(typed.value, onValueChange: { typed.value = $0.filter(\.isNumber) }, modifier: Modifier.focusedWhenShown().fillMaxWidth(),
                      placeholder: "PIN", mask: "•", onSubmit: {
                          let pin = typed.value
                          typed.value = ""
                          if !pin.isEmpty { send(.pinEntered(pin)) }
                      })
        }
    }
    BackHandler {
        typed.value = ""
        send(.pinCancelled)
    }
}
