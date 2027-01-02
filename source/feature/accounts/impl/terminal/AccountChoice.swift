import CoreTerminalUI

/// One row of the accounts as a choice: a server to sign in to, a person on it, or a profile under
/// a person.
func choiceOf(_ row: AccountRow) -> Choice {
    let server = "\(row.serverName) · \(nameOf(row.kind))"
    guard let user = row.user else {
        return Choice(
            id: row.baseUrl,
            label: "Sign in to \(row.serverName)",
            detail: nameOf(row.kind),
        )
    }
    let marks = [row.signedIn ? "signed in" : nil, row.locked ? "PIN" : nil].compactMap { $0 }
    if let sub = row.subAccount {
        // A timed profile is refused here (`AccountsScreen`), and its row says so.
        let said = sub.timed ? ["not in the terminal yet"] : marks
        return Choice(
            id: "\(row.baseUrl) \(user.userId) \(sub.id)",
            label: "   \(sub.name)",
            detail: ([sub.ageLabel] + said).joined(separator: " · "),
        )
    }
    return Choice(
        id: "\(row.baseUrl) \(user.userId)",
        label: user.name,
        detail: ([server] + marks).joined(separator: " · "),
    )
}
