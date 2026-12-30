import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

public let timedProfilesRefused = "Timed and child profiles are not supported in the terminal yet."
/// The id of the last row: adding a server.
private let addServerRow = "add-server"

/// The list of accounts. Child and timed profiles are listed and refused: until the terminal controls what plays, their limits would
/// not hold here.
@Composable
func AccountsScreen(_ state: AccountsState, canLeave: Bool, eventSink send: EventSink<AccountsEvent>) {
    let notices = LocalNotices.current
    let rows = state.rows
    let choices = rows.map(choiceOf) + [Choice(id: addServerRow, label: "Add a server")]
    let asksPin = state.pinPrompt != nil

    // A timed profile is never signed in here, so there is no time to pick: should the presenter ask, the answer is no.
    LaunchedEffect(state.timePicker != nil) { _ in
        if state.timePicker != nil {
            send(.pinCancelled)
            notices.show(timedProfilesRefused)
        }
    }

    Column(Modifier.fillMaxSize()) {
        Panel("Accounts", modifier: Modifier.weight(1).fillMaxWidth()) {
            Column(Modifier.fillMaxSize().padding(horizontal: 1), spacing: 1) {
                if let notice = state.notice { Text(notice, color: .yellow) }
                if state.loadingMessage != nil {
                    WaitingLine("Reading the saved accounts…", style: .dim)
                } else if !asksPin {
                    Text("Who is watching?")
                    ChoiceList(choices, modifier: Modifier.weight(1), onPicked: { index in
                        guard index < rows.count else {
                            send(.addServerClicked)
                            return
                        }
                        let row = rows[index]
                        if row.subAccount != nil {
                            notices.show(timedProfilesRefused)
                        } else {
                            send(.accountClicked(baseUrl: row.baseUrl, userId: row.user?.userId, subAccountId: nil))
                        }
                    })
                }
            }
        }
        StatusLine(keys: asksPin ? "enter sign in · esc cancel" : "↑↓ choose · enter sign in · " + (canLeave ? "esc back" : "esc esc quit"))
    }
    if !canLeave { QuitsOnSecondEscape() }
    BackHandler(enabled: canLeave) { send(.backPressed) }
    if let prompt = state.pinPrompt { PinDialog(prompt, send: send) }
}
