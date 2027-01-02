import CoreNavigation
import CoreStorageApi
import DataAccountApi
import DataAccountImpl
import FeatureAccountsApi
import FeatureShellFakes
import IntegrationsTraktApi
import SdkApi
import SdkSession
import XCTest

@testable import FeatureAccountsImpl

private typealias ParentalTester = FeatureShellFakes.PresenterTester<ParentalPresenter>

private let pinChangeWait = "That PIN isn't right. Try again."
private let mismatch = "The two didn't match. Start again."

/// Port of the Kotlin `ParentalPresenterTest`, over the real sub account repository and a store in
/// memory.
@MainActor
final class ParentalPresenterTests: XCTestCase {
    private let locks = ParentalLockStore()
    private let trakt = ParentalTrakt()
    private let clock = ParentalClock()
    private let signInManager = FeatureShellFakes.FakeSignInManager(FeatureShellFakes.ownerGraph())
    private lazy var accounts = DefaultSubAccountRepository(
        signInManager: signInManager,
        accountLockStore: locks,
        pinAttempts: PinAttempts(accountClock: clock),
        accountClock: clock,
    )

    private func open() async throws -> ParentalTester {
        let repository = accounts
        let screen = ParentalTester { [signInManager, trakt] in
            ParentalPresenter(
                signInManager: signInManager,
                subAccountRepository: repository,
                traktAccounts: trakt,
            )
        }
        try await wait(screen) { !$0.loading }
        return screen
    }

    /// PINs are hashed slowly on purpose, so this waits much longer than a screen needs.
    private func wait(
        _ screen: ParentalTester,
        file: StaticString = #filePath,
        line: UInt = #line,
        until holds: (ParentalState) -> Bool,
    ) async throws {
        for _ in 0..<6000 where !holds(screen.current) {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertTrue(
            holds(screen.current),
            "That state did not come: \(screen.current)",
            file: file,
            line: line,
        )
    }

    private func enter(
        _ pin: String,
        _ screen: ParentalTester,
        until holds: (ParentalState) -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) async throws {
        screen.send(.pinEntered(pin))
        try await wait(screen, file: file, line: line, until: holds)
    }

    private func pick(
        _ index: Int,
        _ screen: ParentalTester,
        until holds: (ParentalState) -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) async throws {
        screen.send(.optionPicked(index))
        try await wait(screen, file: file, line: line, until: holds)
    }

    /// The owner with a PIN and a sub account, Mia, up to age 6.
    private func addMia() async throws -> SubAccount {
        try await accounts.setPin("1234")
        return try await accounts.addSubAccount(name: "Mia", pin: "1111", maxAge: 6)
    }

    func testThePinAndAddSubAccount_areTheLinesAtFirst() async throws {
        let screen = try await open()
        XCTAssertEqual(screen.current.lines.map(\.label), ["Set PIN", "Add sub account"])
        XCTAssertEqual(
            screen.current.lines[0].detail,
            "4 digits, asked before signing in as First. Needed for sub accounts",
        )
        XCTAssertEqual(screen.current.userName, "First")
        XCTAssertNil(screen.current.pinPrompt)
        XCTAssertNil(screen.current.picker)
        XCTAssertNil(screen.current.traktPanel)
    }

    func testAPinIsTypedTwice_andThenSubAccountsCanBeAdded() async throws {
        let screen = try await open()
        screen.send(.setPinClicked)
        try await wait(screen) { $0.pinPrompt?.title == "Choose a 4-digit PIN" }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("9999", screen) { $0.pinPrompt?.message == mismatch }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("1234", screen) { $0.notice == "PIN set" && $0.pinPrompt == nil }
        let isRight = try await accounts.checkPin("1234")
        XCTAssertTrue(isRight)
        XCTAssertEqual(screen.current.lines.map(\.label), ["Change PIN", "Add sub account"])
        XCTAssertEqual(screen.current.lines[0].detail, "Asked before signing in as First")
    }

    func testASubAccountIsMadeStepByStep_andItsLookChanged() async throws {
        try await accounts.setPin("1234")
        let screen = try await open()
        screen.send(.addSubAccountClicked)
        try await wait(screen) { $0.newName == "" }
        screen.send(.nameDone)  // no name yet: stays
        screen.send(.nameChanged("   "))
        try await wait(screen) { $0.newName == "   " }
        screen.send(.nameDone)  // nor with only spaces
        try await screen.settle()
        XCTAssertNil(screen.current.pinPrompt)
        screen.send(.nameChanged(" Mia "))
        try await wait(screen) { $0.newName == " Mia " }
        screen.send(.nameDone)
        try await wait(screen) { $0.pinPrompt?.title == "Choose Mia's PIN" && $0.newName == nil }
        try await enter("1111", screen) { $0.pinPrompt?.title == "Enter Mia's PIN again" }
        try await enter("2222", screen) {
            $0.pinPrompt?.title == "Choose Mia's PIN" && $0.pinPrompt?.message == mismatch
        }
        try await enter("1111", screen) { $0.pinPrompt?.title == "Enter Mia's PIN again" }
        try await enter("1111", screen) { $0.picker?.title == "Mia's look" }
        XCTAssertEqual(
            screen.current.picker?.options.map(\.label),
            ["Full app", "Simple", "Poster grid"],
        )
        XCTAssertNil(screen.current.picker?.selected)
        try await pick(SubAccountLook.allCases.firstIndex(of: .grid)!, screen) {
            $0.picker?.title == "A time limit for Mia?"
        }
        try await pick(1, screen) { $0.picker?.title == "Mia's age limit" }
        XCTAssertEqual(screen.current.picker?.options.first?.label, "All ages")
        XCTAssertEqual(screen.current.picker?.options.last?.label, "Up to 17")
        try await pick(ParentalText.ages.firstIndex(of: 6)!, screen) { $0.lines.count == 3 }
        XCTAssertEqual(
            screen.current.lines[1].detail,
            "Poster grid · Timed · Up to age 6 · OK to change",
        )
        XCTAssertEqual(
            screen.current.notice,
            "Mia's account added: pick it on the Accounts screen",
        )
        XCTAssertNil(screen.current.picker)

        screen.send(screen.current.lines[1].onOk)
        try await wait(screen) { $0.picker?.title == "Mia" }
        XCTAssertEqual(
            screen.current.picker?.options.map(\.label),
            ["Look", "Time limit", "Age limit", "Trakt", "Remove account"],
        )
        try await pick(0, screen) { $0.picker?.title == "Mia's look" }
        XCTAssertEqual(
            screen.current.picker?.selected,
            SubAccountLook.allCases.firstIndex(of: .grid),
        )
        try await pick(SubAccountLook.allCases.firstIndex(of: .full)!, screen) {
            $0.notice == "Look changed" && $0.picker == nil
        }
        let saved = try await accounts.subAccounts()
        XCTAssertEqual(saved.map(\.look), [.full])
        XCTAssertEqual(saved.map(\.name), ["Mia"])
    }

    func testASubAccountsTimeAndAgeLimitsAreChanged() async throws {
        let mia = try await addMia()
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(1, screen) { $0.picker?.title == "Mia's time limit" }
        XCTAssertEqual(screen.current.picker?.selected, 0)
        try await pick(1, screen) { $0.notice == "Time limit on: a time is asked at sign-in" }
        var saved = try await accounts.subAccounts()
        XCTAssertEqual(saved.map(\.timed), [true])

        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(1, screen) { $0.picker?.selected == 1 }
        try await pick(0, screen) { $0.notice == "Time limit off" }

        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(2, screen) { $0.picker?.title == "Mia's age limit" }
        XCTAssertEqual(screen.current.picker?.selected, ParentalText.ages.firstIndex(of: 6))
        try await pick(ParentalText.ages.count - 1, screen) { $0.notice == "Age limit changed" }
        saved = try await accounts.subAccounts()
        XCTAssertEqual(saved.map(\.maxAge), [17])
        XCTAssertEqual(saved.map(\.timed), [false])

        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(2, screen) { $0.picker?.title == "Mia's age limit" }
        try await pick(0, screen) { $0.lines[1].detail == "Simple · All ages · OK to change" }
    }

    func testAnIndexThatIsNotAChoice_isIgnored() async throws {
        let mia = try await addMia()
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        screen.send(.optionPicked(9))
        try await screen.settle()
        XCTAssertEqual(screen.current.picker?.title, "Mia")
        try await pick(2, screen) { $0.picker?.title == "Mia's age limit" }
        screen.send(.optionPicked(99))
        try await screen.settle()
        XCTAssertEqual(screen.current.picker?.title, "Mia's age limit")
        XCTAssertNil(screen.current.notice)
    }

    func testChangingThePin_asksForTheCurrentOneFirst() async throws {
        try await accounts.setPin("1234")
        let screen = try await open()
        screen.send(.setPinClicked)
        try await wait(screen) {
            $0.pinPrompt?.title == "Enter your current PIN" && $0.pinPrompt?.message == nil
        }
        try await enter("0000", screen) { $0.pinPrompt?.message == pinChangeWait }
        XCTAssertEqual(screen.current.pinPrompt?.title, "Enter your current PIN")
        try await enter("1234", screen) {
            $0.pinPrompt?.title == "Choose a 4-digit PIN" && $0.pinPrompt?.message == nil
        }
        try await enter("5678", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("5678", screen) { $0.notice == "PIN set" }
        let isRight = try await accounts.checkPin("5678")
        XCTAssertTrue(isRight)
    }

    func testTooManyWrongPins_saysHowLongToWait() async throws {
        try await accounts.setPin("1234")
        for _ in 0..<4 { _ = try await accounts.checkPin("0000") }
        let screen = try await open()
        screen.send(.setPinClicked)
        try await wait(screen) { $0.pinPrompt != nil }
        try await enter("0000", screen) {
            $0.pinPrompt?.message == "Too many tries. Wait 30 seconds."
        }
    }

    func testASubAccountIsRemovedOnlyOnceConfirmed() async throws {
        let mia = try await addMia()
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(4, screen) { $0.picker?.title == "Remove Mia's account?" }
        XCTAssertEqual(screen.current.picker?.options.map(\.label), ["Keep it", "Remove it"])
        try await pick(0, screen) { $0.picker == nil }  // keep it
        var saved = try await accounts.subAccounts()
        XCTAssertEqual(saved.count, 1)

        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(4, screen) { $0.picker?.title == "Remove Mia's account?" }
        try await pick(1, screen) { $0.notice == "Account removed" }
        saved = try await accounts.subAccounts()
        XCTAssertTrue(saved.isEmpty)
        XCTAssertEqual(screen.current.lines.map(\.label), ["Change PIN", "Add sub account"])
    }

    func testLinkingASubAccountsTrakt_showsItsCodeUntilCancelled() async throws {
        let mia = try await addMia()
        let key = "http://den.media.example sub:\(mia.id)"
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(3, screen) { $0.traktPanel != nil && $0.picker == nil }
        XCTAssertEqual(trakt.calls, ["start \(key)"])
        trakt.set(mia.id, .waiting(userCode: "ABCD1234", url: "https://trakt.example/activate"))
        try await wait(screen) { $0.traktPanel?.code == "ABCD1234" }
        screen.send(.traktPanelAnswered(retry: false))
        try await wait(screen) { $0.traktPanel == nil }
        XCTAssertEqual(trakt.calls, ["start \(key)", "cancel \(key)"])
    }

    func testAFailedTraktLink_canBeTriedAgain_andThePanelClosesOnceLinked() async throws {
        let mia = try await addMia()
        let key = "http://den.media.example sub:\(mia.id)"
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker != nil }
        try await pick(3, screen) { $0.traktPanel != nil }
        trakt.set(mia.id, .failed(message: "expired"))
        try await wait(screen) { $0.traktPanel?.failed == true }
        screen.send(.traktPanelAnswered(retry: true))
        try await screen.settle(until: { trakt.calls.count == 2 })
        XCTAssertEqual(trakt.calls, ["start \(key)", "start \(key)"])
        trakt.set(mia.id, .linked(username: "viewer"))
        try await wait(screen) { $0.traktPanel == nil }
    }

    func testALinkedTrakt_isUnlinked() async throws {
        let mia = try await addMia()
        trakt.set(mia.id, .linked(username: "viewer"))
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) { $0.picker?.options[3].detail == "Linked as viewer: OK unlinks" }
        try await pick(3, screen) { $0.notice == "Trakt unlinked" }
        XCTAssertEqual(trakt.calls, ["unlink http://den.media.example sub:\(mia.id)"])
        XCTAssertNil(screen.current.traktPanel)
        XCTAssertNil(screen.current.picker)
    }

    func testTraktThatIsNotSetUp_isNotOffered() async throws {
        let mia = try await addMia()
        trakt.set(mia.id, .unavailable)
        let screen = try await open()
        screen.send(.subAccountClicked(subAccountId: mia.id))
        try await wait(screen) {
            $0.picker?.options.map(\.label) == [
                "Look", "Time limit", "Age limit", "Remove account",
            ]
        }
        XCTAssertEqual(
            screen.current.picker?.options.last?.detail,
            "And its favourites and watch progress",
        )
        try await pick(3, screen) { $0.picker?.title == "Remove Mia's account?" }
        XCTAssertTrue(trakt.calls.isEmpty)
    }

    func testCancellingForgetsWhatWasTyped() async throws {
        let screen = try await open()
        screen.send(.setPinClicked)
        try await wait(screen) { $0.pinPrompt != nil }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        screen.send(.cancelled)
        try await wait(screen) { $0.pinPrompt == nil }
        screen.send(.pinEntered("1234"))  // nothing is asked: ignored
        try await screen.settle()
        XCTAssertNil(screen.current.notice)
        XCTAssertEqual(screen.current.lines.map(\.label), ["Set PIN", "Add sub account"])
    }

    func testAddingTheFirstSubAccount_asksForTheOwnersPinFirst() async throws {
        let first = "First, a PIN for your own profile"
        let screen = try await open()
        screen.send(.addSubAccountClicked)
        try await wait(screen) { $0.pinPrompt?.title == first }
        XCTAssertEqual(
            screen.current.pinPrompt?.message,
            "Without it, anyone could switch from a child's profile to yours.",
        )
        XCTAssertNil(screen.current.newName)

        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("9999", screen) { $0.pinPrompt?.title == first }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("1234", screen) { $0.newName == "" && $0.pinPrompt == nil }

        let isRight = try await accounts.checkPin("1234")
        XCTAssertTrue(isRight)
        XCTAssertEqual(screen.current.lines.first?.label, "Change PIN")
    }

    func testCancellingTheOwnersPin_addsNothing() async throws {
        let screen = try await open()
        screen.send(.addSubAccountClicked)
        try await wait(screen) { $0.pinPrompt != nil }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        screen.send(.cancelled)
        try await wait(screen) { $0.pinPrompt == nil }

        XCTAssertNil(screen.current.newName)
        let hasPin = try await accounts.hasPin()
        XCTAssertFalse(hasPin)
        let saved = try await accounts.subAccounts()
        XCTAssertTrue(saved.isEmpty)
    }

    func testSubAccountsWithoutAnOwnersPin_startByAskingForOne() async throws {
        try await locks.insertSubAccount(
            StoredSubAccount(
                id: "sub-1",
                baseUrl: "http://den.media.example",
                parentUserId: "u1",
                name: "Mia",
                maxAge: 6,
                pin: StoredPin(hash: "aa", salt: "bb"),
                createdAtMillis: 0,
                lastUsedAtMillis: 0,
            )
        )
        let screen = try await open()
        try await wait(screen) { $0.pinPrompt?.title == "First, a PIN for your own profile" }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("1234", screen) { $0.notice == "PIN set" }
        XCTAssertNil(screen.current.newName)
        XCTAssertNil(screen.current.pinPrompt)
    }

    func testAnOptionPickedTwice_addsOneAccount() async throws {
        try await accounts.setPin("1234")
        let screen = try await open()
        screen.send(.addSubAccountClicked)
        try await wait(screen) { $0.newName != nil }
        screen.send(.nameChanged("Mia"))
        screen.send(.nameDone)
        try await wait(screen) { $0.pinPrompt != nil }
        try await enter("1111", screen) { $0.pinPrompt?.title == "Enter Mia's PIN again" }
        try await enter("1111", screen) { $0.picker?.title == "Mia's look" }
        try await pick(0, screen) { $0.picker?.title == "A time limit for Mia?" }
        try await pick(0, screen) { $0.picker?.title == "Mia's age limit" }
        screen.send(.optionPicked(0))
        screen.send(.optionPicked(0))
        try await wait(screen) { $0.lines.count == 3 }
        try await screen.settle()
        let saved = try await accounts.subAccounts()
        XCTAssertEqual(saved.count, 1)
    }

    func testASaveThatFails_saysSo() async throws {
        let screen = try await open()
        locks.failsWrites = true
        screen.send(.setPinClicked)
        try await wait(screen) { $0.pinPrompt != nil }
        try await enter("1234", screen) { $0.pinPrompt?.title == "Enter it again" }
        try await enter("1234", screen) {
            $0.notice == "That didn't work. Try again." && $0.pinPrompt == nil
        }
    }

    func testAccountsThatCannotBeRead_saySo() async throws {
        locks.failsReads = true
        let screen = try await open()
        try await wait(screen) { $0.notice == "Couldn't read the saved accounts." }
        XCTAssertTrue(screen.current.lines.isEmpty)
    }

    func testBack_goesBack() async throws {
        let screen = try await open()
        screen.send(.backPressed)
        XCTAssertEqual(screen.navigator.calls, [.back])
    }
}
