import CoreStorageApi
import SafeDI

/// The reports as one record, with the number the next one gets.
struct SavedReports: Codable, Sendable {
    struct Row: Codable, Sendable {
        var report: StoredEndingReport
        var sentAtMillis: Int64?
    }

    var nextId: Int64 = 1
    var rows: [Row] = []
}

/// `EndingReportStore` in the browser.
@Instantiable(fulfillingAdditionalTypes: [EndingReportStore.self])
public final class WebEndingReportStore: EndingReportStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public func save(_ report: StoredEndingReport) async throws {
        try await storageDatabase.changeRecord(SharedRecord.reports.key, empty: SavedReports()) {
            reports in
            var numbered = report
            numbered.id = reports.nextId
            reports.nextId += 1
            reports.rows.append(SavedReports.Row(report: numbered))
        }
    }

    public func unsent() async throws -> [StoredEndingReport] {
        let reports: SavedReports =
            try await storageDatabase.record(SharedRecord.reports.key) ?? SavedReports()
        return reports.rows.filter { $0.sentAtMillis == nil }.map(\.report)
            .sorted { $0.reportedAtMillis < $1.reportedAtMillis }
    }

    public func markSent(id: Int64, atMillis: Int64) async throws {
        try await storageDatabase.changeRecord(SharedRecord.reports.key, empty: SavedReports()) {
            reports in
            guard let place = reports.rows.firstIndex(where: { $0.report.id == id }) else { return }
            reports.rows[place].sentAtMillis = atMillis
        }
    }
}
