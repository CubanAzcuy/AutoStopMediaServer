/// A "bad ending" report as saved: who, which title, where it was (`positionMs`) and its length.
public struct StoredEndingReport: Codable, Hashable, Sendable {
    public var id: Int64
    public var baseUrl: String
    public var accountId: String
    public var accountName: String
    public var itemId: String
    public var title: String
    public var filePath: String?
    public var positionMs: Int64
    public var runtimeMs: Int64?
    public var reportedAtMillis: Int64

    public init(
        id: Int64 = 0,
        baseUrl: String,
        accountId: String,
        accountName: String,
        itemId: String,
        title: String,
        filePath: String?,
        positionMs: Int64,
        runtimeMs: Int64?,
        reportedAtMillis: Int64,
    ) {
        self.id = id
        self.baseUrl = baseUrl
        self.accountId = accountId
        self.accountName = accountName
        self.itemId = itemId
        self.title = title
        self.filePath = filePath
        self.positionMs = positionMs
        self.runtimeMs = runtimeMs
        self.reportedAtMillis = reportedAtMillis
    }
}

/// "Bad ending" reports, as rows: saved, read back until sent, marked sent.
public protocol EndingReportStore: Sendable {
    func save(_ report: StoredEndingReport) async throws

    /// The reports not sent yet, oldest first.
    func unsent() async throws -> [StoredEndingReport]

    func markSent(id: Int64, atMillis: Int64) async throws
}
