import CorePictures
import XCTest

/// A fetcher that answers when the test says so.
@MainActor
private final class FakeFetcher: PictureFetcher {
    var asked: [PictureSource] = []
    var released: [String] = []
    var cancelled = 0
    var isHeld = false

    func fetch(_ source: PictureSource) async throws -> FetchedPicture {
        asked.append(source)
        while isHeld {
            if Task.isCancelled {
                cancelled += 1
                throw CancellationError()
            }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return FetchedPicture(address: "made:\(source.url)", bytes: 10)
    }

    func release(_ picture: FetchedPicture) { released.append(picture.address) }
}

@MainActor
final class PictureCacheTests: XCTestCase {
    private let one = PictureSource(url: "http://media.example/1")
    private let two = PictureSource(url: "http://media.example/2")
    private let three = PictureSource(url: "http://media.example/3")

    func testTheSamePictureIsAskedForOnce() async throws {
        let fetcher = FakeFetcher()
        let cache = PictureCache(fetcher: fetcher, limit: 100)
        async let first = cache.take(one)
        async let second = cache.take(one)
        let pictures = try await [first, second, try await cache.take(one)]
        XCTAssertEqual(Set(pictures.map(\.address)), ["made:http://media.example/1"])
        XCTAssertEqual(fetcher.asked, [one])
    }

    func testOverTheLimitTheOneUnusedLongestGoes_neverOneInUse() async throws {
        let fetcher = FakeFetcher()
        let cache = PictureCache(fetcher: fetcher, limit: 20)
        _ = try await cache.take(one)
        _ = try await cache.take(two)
        _ = try await cache.take(three)
        XCTAssertEqual(fetcher.released, [], "all three are on the page")
        cache.giveBack(two)
        XCTAssertEqual(fetcher.released, ["made:http://media.example/2"])
        cache.giveBack(one)
        cache.giveBack(three)
        XCTAssertEqual(fetcher.released.count, 1, "within the limit again")
    }

    func testARequestEndsWhenNobodyWantsItAnyMore() async {
        let fetcher = FakeFetcher()
        fetcher.isHeld = true
        let cache = PictureCache(fetcher: fetcher, limit: 100)
        let first = Task { try await cache.take(one) }
        let second = Task { try await cache.take(one) }
        await waitUntil { fetcher.asked.count == 1 }
        for _ in 0..<10 { await Task.yield() }
        first.cancel()
        try? await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertEqual(fetcher.cancelled, 0, "the other still wants it")
        second.cancel()
        await waitUntil { fetcher.cancelled == 1 }
        XCTAssertEqual(fetcher.cancelled, 1)
    }

    func testClearingReleasesEverything() async throws {
        let fetcher = FakeFetcher()
        let cache = PictureCache(fetcher: fetcher, limit: 100)
        _ = try await cache.take(one)
        cache.clear()
        XCTAssertEqual(fetcher.released, ["made:http://media.example/1"])
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<2000 where !condition() { try? await Task.sleep(nanoseconds: 1_000_000) }
    }
}
