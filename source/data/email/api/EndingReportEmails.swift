/// Emails the "bad ending" reports saved on this device (`EndingReports` saves them) to the owner. One that can't be sent stays saved and goes
/// next time.
public protocol EndingReportEmails: Sendable {
    /// Emails every saved report not sent yet, oldest first; stops at the first that fails. Runs in the background: it carries on after the
    /// screen that asked closes.
    func sendUnsent()
}
