import CoreStorageApi
import Foundation
import SdkApi
import XCTest

@testable import CoreStorageImpl

/// Moved by hand: what "now" is when a row is saved.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var millis: Int64

    init(_ millis: Int64) { self.millis = millis }

    var nowMillis: Int64 {
        get { lock.withLock { millis } }
        set { lock.withLock { millis = newValue } }
    }
}

/// Every store on one in-memory database, with foreign keys on like the app.
struct TestStores {
    let database: StorageDatabase
    let clock: TestClock
    let servers: SqlServerStore
    let locks: SqlAccountLockStore
    let items: SqlAccountItemStore
    let catalog: SqlCatalogStore
    let traktLinks: SqlTraktLinkStore
    let reports: SqlEndingReportStore
    let devices: SqlDeviceStore
    let display: SqlDisplaySettingsStore

    init() throws {
        let database = try StorageDatabase.inMemory()
        let clock = TestClock(1_000)
        let now: @Sendable () -> Int64 = { clock.nowMillis }
        self.database = database
        self.clock = clock
        servers = SqlServerStore(storageDatabase: database, now: now)
        locks = SqlAccountLockStore(storageDatabase: database, now: now)
        items = SqlAccountItemStore(storageDatabase: database, now: now)
        catalog = SqlCatalogStore(storageDatabase: database, now: now)
        traktLinks = SqlTraktLinkStore(storageDatabase: database)
        reports = SqlEndingReportStore(storageDatabase: database)
        devices = SqlDeviceStore(storageDatabase: database, now: now)
        display = SqlDisplaySettingsStore(storageDatabase: database)
    }
}

func film(
    _ itemId: String = "m1",
    title: String = "Film",
    kind: CatalogKind = .movie,
    runtimeMs: Int64? = nil,
) -> CatalogItem {
    CatalogItem(
        itemId: itemId,
        kind: kind,
        title: title,
        sortName: title.lowercased(),
        year: 2000,
        overview: nil,
        genres: [],
        officialRating: "PG",
        posterUrl: nil,
        runtimeMs: runtimeMs,
    )
}

func review(ageRecommendation: Int? = 8, contentAreas: [ContentAreaLevel] = []) -> CommonSenseReview
{
    CommonSenseReview(
        url: "https://media.example/film",
        title: "Film",
        year: 2000,
        mediaType: "movie",
        ageRecommendation: ageRecommendation,
        officialRating: "PG",
        overallRating: 4,
        parentsSay: nil,
        kidsSay: nil,
        verdict: nil,
        contentAreas: contentAreas,
    )
}

/// The stream's first value.
func first<Value: Sendable>(_ stream: AsyncStream<Value>) async -> Value? {
    for await value in stream { return value }
    return nil
}
