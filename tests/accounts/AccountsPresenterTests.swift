import CoreNavigation
import CoreStorageApi
import DataAccountApi
import FeatureAccountsApi
import FeatureMainApi
import FeatureServerAddApi
import SdkApi
import SdkSession
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureAccountsImpl

private let first = savedUser("u1", "First")
private let second = savedUser("u2", "Second")
private let kid = SubAccount(id: "s1", name: "Kid", maxAge: 6, timed: true)

@MainActor
final class AccountsPresenterTests: XCTestCase {
    private let repository = FakeAccountRepository([
        ServerAccounts(
            server: den,
            users: [
                UserAccount(user: first, hasPin: true, subAccounts: [kid]),
                UserAccount(user: second, hasPin: false, subAccounts: []),
            ],
        ),
        ServerAccounts(server: attic, users: []),
    ])
    private let signInManager = FakeSignInManager()

    private func open() async throws -> PresenterTester<AccountsPresenter> {
        let screen = PresenterTester { [repository, signInManager] in
            AccountsPresenter(accountRepository: repository, signInManager: signInManager)
        }
        try await screen.state { $0.loadingMessage == nil }
        return screen
    }

    private func click(_ screen: PresenterTester<AccountsPresenter>, _ name: String) {
        let row = screen.current.rows.first {
            ($0.subAccount?.name ?? $0.user?.name ?? $0.serverName) == name
        }!
        screen.send(
            .accountClicked(
                baseUrl: row.baseUrl,
                userId: row.user?.userId,
                subAccountId: row.subAccount?.id,
            )
        )
    }

    private let home = RecordingNavigator.Call.goTo([AnyNavKey(Main())])

    func testARowPerUser_theirSubAccounts_andAServerWithNoOne() async throws {
        let screen = try await open()
        let rows = screen.current.rows
        XCTAssertEqual(
            rows.map { [$0.serverName, $0.subAccount?.name ?? $0.user?.name ?? "-"] },
            [["Den", "First"], ["Den", "Kid"], ["Den", "Second"], ["Attic", "-"]],
        )
        XCTAssertEqual(rows.map(\.locked), [true, true, false, false])
        XCTAssertEqual(rows[1].subAccount?.ageLabel, "Simple · Timed · Up to age 6")
    }

    func testTheAccountInUse_isMarked_andTheNoticeShown() async throws {
        signInManager.graph = SessionGraph(
            active: .owner(PrimaryAccountOwner(server: den, user: second)),
            library: NoLibrary(),
        )
        signInManager.signOutNotice = "Time's up"
        let screen = try await open()
        try await screen.settle(until: {
            screen.current.rows.map(\.signedIn) == [false, false, true, false]
                && screen.current.notice == "Time's up"
        })
        XCTAssertEqual(screen.current.rows.map(\.signedIn), [false, false, true, false])
        XCTAssertEqual(screen.current.notice, "Time's up")
    }

    func testPickingAUserWithNoPin_signsIn_andGoesHome() async throws {
        let screen = try await open()
        click(screen, "Second")
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(
            repository.signIns,
            [.init(userId: "u2", subAccountId: nil, pin: nil, allowance: nil)],
        )
        XCTAssertEqual(screen.navigator.calls, [home])
        XCTAssertNil(screen.current.pinPrompt)
    }

    func testAPinIsAskedFor_aWrongOneTriesAgain_andTheRightOneGoesHome() async throws {
        repository.signInResults = [.pinNeeded, .wrongPin, .signedIn]
        let screen = try await open()
        click(screen, "First")
        try await screen.state {
            $0.pinPrompt?.title == "Enter First's PIN" && $0.pinPrompt?.message == nil
        }
        screen.send(.pinEntered("0000"))
        try await screen.state { $0.pinPrompt?.message == "That PIN isn't right. Try again." }
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        screen.send(.pinEntered("1234"))
        try await screen.state { $0.pinPrompt == nil }
        XCTAssertEqual(repository.signIns.map(\.pin), [nil, "0000", "1234"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testTooManyWrongPins_saysHowLongToWait() async throws {
        repository.signInResults = [.pinNeeded, .lockedOut(wait: .seconds(30))]
        let screen = try await open()
        click(screen, "First")
        try await screen.state { $0.pinPrompt != nil }
        screen.send(.pinEntered("0000"))
        try await screen.state { $0.pinPrompt?.message == "Too many tries. Wait 30 seconds." }
    }

    func testAUserWithNoPin_needsAParentsPin_onATvWithChildProfiles() async throws {
        repository.signInResults = [.parentPinNeeded, .wrongPin, .signedIn]
        let screen = try await open()
        click(screen, "Second")
        try await screen.state {
            $0.pinPrompt?.title == "A parent's PIN"
                && $0.pinPrompt?.message
                    == "This profile has no PIN, and this TV has child profiles."
        }
        screen.send(.pinEntered("1111"))
        try await screen.state {
            $0.pinPrompt?.title == "A parent's PIN"
                && $0.pinPrompt?.message == "That PIN isn't right. Try again."
        }
        screen.send(.pinEntered("1234"))
        try await screen.state { $0.pinPrompt == nil }
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testATimedSubAccount_isAskedHowLong_thenSignsInWithThePinAndTheTime() async throws {
        repository.signInResults = [.pinNeeded, .timeNeeded, .signedIn]
        let screen = try await open()
        click(screen, "Kid")
        try await screen.state { $0.pinPrompt?.title == "Enter Kid's PIN" }
        screen.send(.pinEntered("1111"))
        let asked = try await screen.state { $0.timePicker != nil }
        XCTAssertEqual(asked.timePicker?.title, "How long can Kid watch?")
        XCTAssertEqual(
            asked.timePicker?.options.map(\.label),
            [
                "15 minutes", "30 minutes", "45 minutes", "1 hour", "1 h 30 min", "1 h 45 min",
                "2 hours", "3 hours",
            ],
        )
        XCTAssertNil(asked.pinPrompt)
        screen.send(.timePicked(minutes: 60))
        try await screen.state { $0.timePicker == nil }
        XCTAssertEqual(
            repository.signIns.last,
            .init(userId: "u1", subAccountId: "s1", pin: "1111", allowance: .seconds(3600)),
        )
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testCancel_closesThePinSheet() async throws {
        repository.signInResults = [.pinNeeded]
        let screen = try await open()
        click(screen, "First")
        try await screen.state { $0.pinPrompt != nil }
        screen.send(.pinCancelled)
        try await screen.state { $0.pinPrompt == nil }
    }

    func testAddServer_andAnEmptyServer_openTheAddScreen() async throws {
        let screen = try await open()
        screen.send(.addServerClicked)
        try await screen.settle(until: { screen.navigator.calls.count == 1 })
        click(screen, "Attic")
        try await screen.settle(until: { screen.navigator.calls.count == 2 })
        XCTAssertEqual(
            screen.navigator.calls,
            [.push(AnyNavKey(ServerAdd())), .push(AnyNavKey(ServerAdd(baseUrl: attic.baseUrl)))],
        )
    }

    func testAddServer_asksForAParentsPinFirst() async throws {
        repository.parentResults = [.needed, .wrong, .lockedOut(wait: .seconds(120)), .passed]
        let screen = try await open()
        screen.send(.addServerClicked)
        try await screen.state {
            $0.pinPrompt?.message == "Adding a server needs a parent's PIN on this TV."
        }
        screen.send(.pinEntered("0000"))
        try await screen.state { $0.pinPrompt?.message == "That PIN isn't right. Try again." }
        screen.send(.pinEntered("0001"))
        try await screen.state { $0.pinPrompt?.message == "Too many tries. Wait 2 minutes." }
        XCTAssertTrue(screen.navigator.calls.isEmpty)
        screen.send(.pinEntered("1234"))
        try await screen.state { $0.pinPrompt == nil }
        XCTAssertEqual(repository.parentPins, [nil, "0000", "0001", "1234"])
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(ServerAdd()))])
    }

    func testAccountsThatCantBeRead_sayso() async throws {
        repository.isBroken = true
        let screen = try await open()
        XCTAssertEqual(screen.current.notice, "Couldn't read the saved accounts.")
    }

    func testBack_leaves() async throws {
        let screen = try await open()
        screen.send(.backPressed)
        XCTAssertEqual(screen.navigator.calls, [.back])
    }
}

private struct NoLibrary: LibraryApi {
    private var error: ApiError { .notSupported(what: "browse") }

    func libraries() async -> ApiResult<[Library]> { .error(error) }
    func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]> {
        .error(error)
    }
    func search(query: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func details(itemId: String) async -> ApiResult<MediaItem> { .error(error) }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func extras(itemId: String) async -> ApiResult<[Extra]> { .error(error) }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> { .error(error) }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .error(error) }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> { .error(error) }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> { .error(error) }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    { .error(error) }
    func fetchHome() async -> ApiResult<Shelves> { .error(error) }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> { .error(error) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(error) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        .error(error)
    }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(error) }
    func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> { .error(error) }
}
