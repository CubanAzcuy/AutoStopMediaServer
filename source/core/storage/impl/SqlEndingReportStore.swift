import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// `EndingReportStore` on the app's SQLite database (EndingReport.sq).
@Instantiable(fulfillingAdditionalTypes: [EndingReportStore.self])
public final class SqlEndingReportStore: EndingReportStore, Instantiable {
    @Received let storageDatabase: StorageDatabase

    public init(storageDatabase: StorageDatabase) {
        self.storageDatabase = storageDatabase
    }

    public func save(_ report: StoredEndingReport) async throws {
        try await storageDatabase.writer.write { db in
            try EndingReportQueries.insertReport(
                db,
                base_url: report.baseUrl,
                account_id: report.accountId,
                account_name: report.accountName,
                item_id: report.itemId,
                title: report.title,
                file_path: report.filePath,
                position_ms: report.positionMs,
                runtime_ms: report.runtimeMs,
                reported_at: report.reportedAtMillis,
            )
        }
    }

    public func unsent() async throws -> [StoredEndingReport] {
        try await storageDatabase.writer.read { db in
            try EndingReportQueries.unsent().fetchAll(db)
                .map { row in
                    StoredEndingReport(
                        id: row.id,
                        baseUrl: row.baseUrl,
                        accountId: row.accountId,
                        accountName: row.accountName,
                        itemId: row.itemId,
                        title: row.title,
                        filePath: row.filePath,
                        positionMs: row.positionMs,
                        runtimeMs: row.runtimeMs,
                        reportedAtMillis: row.reportedAt,
                    )
                }
        }
    }

    public func markSent(id: Int64, atMillis: Int64) async throws {
        try await storageDatabase.writer.write { db in
            try EndingReportQueries.markSent(db, sent_at: atMillis, id: id)
        }
    }
}
