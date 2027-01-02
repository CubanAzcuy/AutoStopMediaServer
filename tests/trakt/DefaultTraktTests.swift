import CoreStorageApi
import DataLibraryApi
import IntegrationsTraktApi
import XCTest

@testable import IntegrationsTraktImpl

private let waitingForCode = TraktLink.waiting(
    userCode: "ABCD1234",
    url: "https://trakt.tv/activate",
)

/// Linking: the state machine.
final class TraktAccountsTests: XCTestCase {
    func testLinkingShowsTheCodeThenTheAccount() async throws {
        let setup = try TraktSetup()
        let log = LinkLog(setup.trakt.link(account: rob))
        await eventually { log.links == [.notLinked] }

        setup.trakt.startLinking(account: rob)
        await eventually { log.links.last == waitingForCode }

        await setup.clock.wake()
        await setup.clock.wake()
        await eventually { log.links.last == .linked(username: "viewer") }
        XCTAssertEqual(setup.clock.elapsed(), .seconds(10))
        // Never back to not linked on the way.
        XCTAssertEqual(log.links.filter { $0 == .notLinked }.count, 1)
        // Only the account that linked.
        let other = await setup.linkNow(mia)
        XCTAssertEqual(other, .notLinked)
        let saved = await setup.stored()
        XCTAssertEqual(
            saved,
            StoredTraktLink(
                username: "viewer",
                accessToken: "access",
                refreshToken: "refresh",
                expiresAtMillis: 10_000 + 90 * dayMillis,
            ),
        )
    }

    func testASubAccountLinksItsOwn() async throws {
        let setup = try TraktSetup(ScriptedTrakt(pollsBeforeApproval: 0))
        setup.trakt.startLinking(account: mia)
        await setup.clock.wake()
        await eventually { await setup.linkNow(mia) == .linked(username: "viewer") }
        let owner = await setup.linkNow(rob)
        XCTAssertEqual(owner, .notLinked)
    }

    func testStartingShowsAtOnce() async throws {
        let api = ScriptedTrakt()
        let gate = Gate()
        api.onStart = { try await gate.wait() }
        let setup = try TraktSetup(api)
        setup.trakt.startLinking(account: rob)
        let link = await setup.linkNow()
        XCTAssertEqual(link, .starting)
        setup.trakt.cancelLinking(account: rob)
    }

    func testCancellingGoesBackToNotLinked() async throws {
        let setup = try TraktSetup(ScriptedTrakt(pollsBeforeApproval: 100))
        setup.trakt.startLinking(account: rob)
        await eventually { setup.clock.sleeperCount == 1 }
        setup.trakt.cancelLinking(account: rob)
        await eventually { setup.clock.sleeperCount == 0 }
        let link = await setup.linkNow()
        XCTAssertEqual(link, .notLinked)
        XCTAssertEqual(setup.api.polls, 0)
    }

    func testCancellingWhileLinkedAgainGoesBackToTheSignIn() async throws {
        let setup = try TraktSetup(ScriptedTrakt(pollsBeforeApproval: 100))
        try await setup.signIn()
        setup.trakt.startLinking(account: rob)
        await eventually { await setup.linkNow() == waitingForCode }
        setup.trakt.cancelLinking(account: rob)
        let link = await setup.linkNow()
        XCTAssertEqual(link, .linked(username: "viewer"))
    }

    func testStartingAgainReplacesTheFirst() async throws {
        let setup = try TraktSetup(ScriptedTrakt(pollsBeforeApproval: 100))
        setup.trakt.startLinking(account: rob)
        await eventually { setup.clock.sleeperCount == 1 }
        setup.trakt.startLinking(account: rob)
        await eventually {
            await setup.linkNow() == waitingForCode && setup.clock.sleeperCount == 1
        }
        await setup.clock.wake()
        await eventually { setup.api.polls == 1 && setup.clock.sleeperCount == 1 }
    }

    func testBeingToldToSlowDownPollsLessOften() async throws {
        let api = ScriptedTrakt()
        let setup = try TraktSetup(api)
        api.onPoll = { [weak api] in
            if api?.polls == 1 { throw TraktException.slowDown }
            return nil
        }
        setup.trakt.startLinking(account: rob)
        var times: [Duration] = []
        for poll in 1...3 {
            await setup.clock.wake()
            await eventually { api.polls == poll }
            times.append(setup.clock.elapsed())
        }
        XCTAssertEqual(times, [.seconds(5), .seconds(15), .seconds(25)])
        setup.trakt.cancelLinking(account: rob)
    }

    func testARefusedCodeFailsAndStartingAgainIsAllowed() async throws {
        let api = ScriptedTrakt()
        api.onPoll = { throw TraktException.failed("Access denied by user") }
        let setup = try TraktSetup(api)
        setup.trakt.startLinking(account: rob)
        await setup.clock.wake()
        await eventually { await setup.linkNow() == .failed(message: "Access denied by user") }
        api.onPoll = nil
        setup.trakt.startLinking(account: rob)
        // The second poll the script sees, so it's approved.
        await setup.clock.wake()
        await eventually { await setup.linkNow() == .linked(username: "viewer") }
    }

    func testACodeNobodyEntersRunsOut() async throws {
        let setup = try TraktSetup(ScriptedTrakt(pollsBeforeApproval: 1_000))
        setup.trakt.startLinking(account: rob)
        await eventually { setup.clock.sleeperCount == 1 }
        setup.clock.advance(by: .seconds(600))
        await setup.clock.wake()
        await eventually {
            await setup.linkNow() == .failed(message: "The code ran out. Start again.")
        }
    }

    func testABuildWithoutAKeyIsUnavailable() async throws {
        let setup = try TraktSetup(ScriptedTrakt(configured: false))
        try await setup.signIn()
        let link = await setup.linkNow()
        XCTAssertEqual(link, .unavailable)
        setup.trakt.startLinking(account: rob)
        let after = await setup.linkNow()
        XCTAssertEqual(after, .unavailable)
        let linked = await setup.trakt.isLinked(account: rob)
        XCTAssertFalse(linked)
    }

    func testUnlinkForgetsTheSignInAndWhatWasWatched() async throws {
        let setup = try TraktSetup()
        try await setup.signIn()
        try await setup.signIn(mia)
        let before = await setup.trakt.watched(account: rob)
        XCTAssertTrue(before.has(matrix))
        try await setup.trakt.unlink(account: rob)
        let link = await setup.linkNow()
        XCTAssertEqual(link, .notLinked)
        let after = await setup.trakt.watched(account: rob)
        XCTAssertTrue(after.isEmpty)
        let other = await setup.linkNow(mia)
        XCTAssertEqual(other, .linked(username: "viewer"))
    }

    func testUnlinkWaitsOutARefreshSoItsTokenIsNotKept() async throws {
        let api = ScriptedTrakt()
        let gate = Gate()
        api.onRefresh = {
            try await gate.wait()
            return TraktTokens(
                accessToken: "new-access",
                refreshToken: "new-refresh",
                expiresInSeconds: 90 * 24 * 3600,
            )
        }
        let setup = try TraktSetup(api)
        try await setup.signIn(expiresInMillis: hourMillis / 2)
        let playing = Task {
            await setup.trakt.scrobble(
                account: rob,
                action: .start,
                media: matrix,
                progressPercent: 0,
            )
        }
        await eventually { api.refreshed.count == 1 }
        let unlinking = Task { try await setup.trakt.unlink(account: rob) }
        // A moment for unlink to get in line behind the refresh.
        try await Task.sleep(nanoseconds: 50_000_000)
        gate.open()
        try await unlinking.value
        await playing.value
        let saved = await setup.stored()
        XCTAssertNil(saved)
    }
}

/// Sync: tokens, scrobbles, what was watched.
final class TraktSyncTests: XCTestCase {
    func testATokenAboutToRunOutIsRefreshedFirst() async throws {
        let setup = try TraktSetup()
        try await setup.signIn(expiresInMillis: hourMillis / 2)
        await setup.trakt.scrobble(account: rob, action: .start, media: matrix, progressPercent: 0)
        XCTAssertEqual(setup.api.refreshed, ["refresh"])
        XCTAssertEqual(setup.api.tokensUsed, ["new-access"])
        let saved = await setup.stored()
        XCTAssertEqual(
            saved,
            StoredTraktLink(
                username: "viewer",
                accessToken: "new-access",
                refreshToken: "new-refresh",
                expiresAtMillis: 90 * dayMillis,
            ),
        )
    }

    /// Trakt's tokens last a day: refreshing one that has hours left would do it on every call.
    func testATokenWithHoursLeftIsUsedAsItIs() async throws {
        let setup = try TraktSetup()
        try await setup.signIn(expiresInMillis: 23 * hourMillis)
        await setup.trakt.scrobble(account: rob, action: .start, media: matrix, progressPercent: 0)
        XCTAssertEqual(setup.api.refreshed, [])
        XCTAssertEqual(setup.api.tokensUsed, ["access"])
    }

    func testCallsAtOnceRefreshOnce() async throws {
        let setup = try TraktSetup()
        try await setup.signIn(expiresInMillis: hourMillis / 2)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<4 {
                group.addTask {
                    await setup.trakt.scrobble(
                        account: rob,
                        action: .start,
                        media: matrix,
                        progressPercent: 0,
                    )
                }
            }
        }
        XCTAssertEqual(setup.api.refreshed, ["refresh"])
        XCTAssertEqual(setup.api.tokensUsed, Array(repeating: "new-access", count: 4))
    }

    func testARevokedSignInIsForgotten() async throws {
        let api = ScriptedTrakt()
        api.onRefresh = { throw TraktException.revoked }
        let setup = try TraktSetup(api)
        try await setup.signIn(expiresInMillis: hourMillis / 2)
        await setup.trakt.scrobble(account: rob, action: .start, media: matrix, progressPercent: 0)
        XCTAssertEqual(api.tokensUsed, [])
        let link = await setup.linkNow()
        XCTAssertEqual(link, .notLinked)
        let saved = await setup.stored()
        XCTAssertNil(saved)
    }

    func testARevokedSignInHasNothingWatched() async throws {
        let api = ScriptedTrakt()
        api.onRefresh = { throw TraktException.revoked }
        let setup = try TraktSetup(api)
        try await setup.signIn(expiresInMillis: hourMillis / 2)
        let watched = await setup.trakt.watched(account: rob)
        XCTAssertTrue(watched.isEmpty)
        XCTAssertEqual(api.watchedAsked, 0)
    }

    func testARefreshThatOnlyFailsKeepsTheSignInAndUsesTheOldTokenWhileItLasts() async throws {
        let api = ScriptedTrakt()
        api.onRefresh = { throw TraktException.failed("Trakt request failed") }
        let setup = try TraktSetup(api)
        try await setup.signIn(expiresInMillis: hourMillis / 2)
        await setup.trakt.scrobble(account: rob, action: .start, media: matrix, progressPercent: 0)
        XCTAssertEqual(api.tokensUsed, ["access"])
        setup.clock.advance(by: .seconds(3600))
        await setup.trakt.scrobble(account: rob, action: .start, media: matrix, progressPercent: 0)
        XCTAssertEqual(api.tokensUsed, ["access"])
        let saved = await setup.stored()
        XCTAssertNotNil(saved)
    }

    func testNotLinkedSendsNothing() async throws {
        let setup = try TraktSetup()
        let linked = await setup.trakt.isLinked(account: rob)
        XCTAssertFalse(linked)
        await setup.trakt.scrobble(account: rob, action: .start, media: matrix, progressPercent: 0)
        await setup.trakt.setWatched(account: rob, media: matrix, watched: true)
        XCTAssertEqual(setup.api.tokensUsed, [])
        XCTAssertEqual(setup.api.added, [])
    }

    func testAFailingScrobbleIsSwallowed() async throws {
        let api = ScriptedTrakt()
        api.onScrobble = { throw TraktException.failed("Trakt returned 503") }
        let setup = try TraktSetup(api)
        try await setup.signIn()
        await setup.trakt.scrobble(account: rob, action: .stop, media: matrix, progressPercent: 90)
        XCTAssertEqual(api.tokensUsed, ["access"])
    }

    func testWatchedIsReadBackAndNotLinkedHasNothing() async throws {
        let setup = try TraktSetup()
        try await setup.signIn()
        let mine = await setup.trakt.watched(account: rob)
        XCTAssertTrue(mine.has(matrix))
        let others = await setup.trakt.watched(account: mia)
        XCTAssertTrue(others.isEmpty)
    }

    func testStoppingNearTheEndOrMarkingByHandShowsAtOnce() async throws {
        let api = ScriptedTrakt()
        api.onWatched = { .nothing }
        let setup = try TraktSetup(api)
        try await setup.signIn()
        let first = await setup.trakt.watched(account: rob)
        XCTAssertFalse(first.has(matrix))

        await setup.trakt.scrobble(account: rob, action: .stop, media: matrix, progressPercent: 79)
        await setup.trakt.scrobble(
            account: rob,
            action: .pause,
            media: matrix,
            progressPercent: 95,
        )
        let early = await setup.trakt.watched(account: rob)
        XCTAssertFalse(early.has(matrix))

        await setup.trakt.scrobble(account: rob, action: .stop, media: matrix, progressPercent: 80)
        let stopped = await setup.trakt.watched(account: rob)
        XCTAssertTrue(stopped.has(matrix))

        await setup.trakt.setWatched(account: rob, media: matrix, watched: false)
        let unmarked = await setup.trakt.watched(account: rob)
        XCTAssertFalse(unmarked.has(matrix))
        XCTAssertEqual(api.removed, [matrix])

        await setup.trakt.setWatched(account: rob, media: matrix, watched: true)
        let marked = await setup.trakt.watched(account: rob)
        XCTAssertTrue(marked.has(matrix))
        XCTAssertEqual(api.added, [matrix])
        XCTAssertEqual(api.watchedAsked, 1)
    }

    func testATraktThatDoesNotAnswerHoldsNothingUp() async throws {
        let api = ScriptedTrakt()
        let gate = Gate()
        api.onWatched = {
            try await gate.wait()
            return .nothing
        }
        let setup = try TraktSetup(api)
        try await setup.signIn()
        let asking = (0..<4).map { _ in Task { await setup.trakt.watched(account: rob) } }
        await eventually { api.watchedAsked == 1 && setup.clock.sleeperCount == 4 }
        for _ in 0..<4 { await setup.clock.wake() }
        for task in asking {
            let watched = await task.value
            XCTAssertTrue(watched.isEmpty)
        }
        // All at once, not one after the other, and the four asked once.
        XCTAssertEqual(setup.clock.elapsed(), .seconds(1))
        XCTAssertEqual(api.watchedAsked, 1)
        gate.open()
    }

    func testASlowAnswerIsThereTheNextTimeAndAnOldOneIsGivenAtOnce() async throws {
        let api = ScriptedTrakt()
        let gate = Gate()
        api.onWatched = {
            try await gate.wait()
            return TraktWatched(movies: [TraktIds(tmdb: 603)], episodes: [])
        }
        let setup = try TraktSetup(api)
        try await setup.signIn()
        let asking = Task { await setup.trakt.watched(account: rob) }
        await setup.clock.wake()
        let first = await asking.value
        XCTAssertTrue(first.isEmpty)
        gate.open()
        await eventually { await setup.trakt.watched(account: rob).has(matrix) }
        XCTAssertEqual(api.watchedAsked, 1)

        // Old by now: still given at once, while it's asked again.
        let second = Gate()
        api.onWatched = {
            try await second.wait()
            return .nothing
        }
        setup.clock.advance(by: .seconds(6 * 60))
        let old = await setup.trakt.watched(account: rob)
        XCTAssertTrue(old.has(matrix))
        await eventually { api.watchedAsked == 2 }
        second.open()
        await eventually { await setup.trakt.watched(account: rob).isEmpty }
    }

    func testATraktThatFailsIsLeftAloneForAWhile() async throws {
        let api = ScriptedTrakt()
        api.onWatched = { throw TraktException.failed("Trakt returned 503") }
        let setup = try TraktSetup(api)
        try await setup.signIn()
        for _ in 0..<3 {
            let watched = await setup.trakt.watched(account: rob)
            XCTAssertTrue(watched.isEmpty)
        }
        XCTAssertEqual(api.watchedAsked, 1)
        setup.clock.advance(by: .seconds(61))
        _ = await setup.trakt.watched(account: rob)
        await eventually { api.watchedAsked == 2 }
    }

    func testPollAnswersMeanWhatTraktSays() {
        XCTAssertEqual(devicePollOf(200), .approved)
        XCTAssertEqual(devicePollOf(400), .pending)
        XCTAssertEqual(devicePollOf(429), .slowDown)
        XCTAssertEqual(devicePollOf(418), .failed(message: "Access denied by user"))
        XCTAssertEqual(devicePollOf(403), .failed(message: "Access denied by user"))
        XCTAssertEqual(devicePollOf(409), .failed(message: "Code already used"))
        XCTAssertEqual(devicePollOf(410), .failed(message: "Code expired, start sign-in again"))
        XCTAssertEqual(devicePollOf(404), .failed(message: "Invalid device code"))
        XCTAssertEqual(devicePollOf(500), .failed(message: "Trakt returned 500 while polling"))
    }

    func testPagesAndRevokedGrantsAreRecognised() {
        XCTAssertEqual(pageCountOf(nil), 1)
        XCTAssertEqual(pageCountOf("odd"), 1)
        XCTAssertEqual(pageCountOf("3"), 3)
        XCTAssertEqual(pageCountOf("0"), 1)
        XCTAssertEqual(pageCountOf("100000"), 200)
        XCTAssertTrue(isRevokedGrant(status: 401, body: #"{"error":"invalid_grant"}"#))
        XCTAssertTrue(isRevokedGrant(status: 400, body: #"{"error":"invalid_grant"}"#))
        XCTAssertFalse(isRevokedGrant(status: 401, body: #"{"error":"invalid_client"}"#))
        XCTAssertFalse(isRevokedGrant(status: 500, body: "invalid_grant"))
    }
}
