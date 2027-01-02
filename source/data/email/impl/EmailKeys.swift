/// Who emails the reports: a Gmail address and an app password for it. Blank ones send nothing.
public struct EmailKeys: Equatable, Sendable {
    /// The Kotlin build's `reports.email` in local.properties, or `REPORTS_EMAIL`.
    public var address: String
    /// The Kotlin build's `reports.gmailAppPassword` in local.properties, or
    /// `REPORTS_GMAIL_APP_PASSWORD`.
    public var appPassword: String

    public init(address: String = "", appPassword: String = "") {
        self.address = address
        self.appPassword = appPassword
    }
}

/// Printed or dumped, it shows neither.
extension EmailKeys: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "EmailKeys" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
