/// The bottom line for each step of adding a server.
func serverAddKeyLine(_ panel: ServerAddPanel, canLeave: Bool) -> String {
    let back = canLeave || panel != .chooseType ? "esc back" : "esc esc quit"
    switch panel {
        case .chooseType, .serversFound: return "↑↓ choose · enter pick · \(back)"
        case .accountServers: return "↑↓ choose · space tick · enter connect · \(back)"
        case .searching: return "^E enter an address · \(back)"
        case .enterAddress: return "enter connect · \(back)"
        case .signInCode(let code):
            return (code.url == nil ? "" : "^O open the page · ")
                + (code.error == nil ? "" : "^N new code · ")
                + (code.offersPassword ? "^P name and password · " : "") + back
        case .signInPassword: return "tab next field · enter sign in · ^K a code instead · \(back)"
        case .connecting, .connectedPartly: return back
    }
}
