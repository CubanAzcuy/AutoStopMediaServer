import CoreNavigation
import CoreStorageApi
import FeatureMainApi
import FeatureSettingsApi
import SdkApi
import SwiftMultiplatformNavigation
import XCTest

@testable import FeatureServerAddImpl

@MainActor
final class ServerAddPresenterTests: XCTestCase {
    private let home = RecordingNavigator.Call.goTo([AnyNavKey(Main())])

    /// Choose Jellyfin and type the address.
    private func toAddress(
        _ screen: PresenterTester,
        _ kind: ServerKind = .jellyfin,
        address: String = "media.example",
    ) async throws {
        screen.send(.typePicked(kind))
        try await screen.state { $0.panel.isEnterAddress }
        screen.send(.addressChanged(address))
        screen.send(.connectClicked)
    }

    private func toPassword(_ screen: PresenterTester) async throws {
        try await toAddress(screen)
        try await screen.state { $0.panel.passwordState != nil }
    }

    private func signIn(_ screen: PresenterTester, _ password: String) {
        screen.send(.nameChanged("Ana"))
        screen.send(.passwordChanged(password))
        screen.send(.signInClicked)
    }

    private func saved(_ kind: ServerKind, _ address: String) -> SavedServer {
        SavedServer(
            baseUrl: address,
            kind: kind,
            name: "Den",
            addedAtMillis: 0,
            lastUsedAtMillis: 0,
        )
    }

    private func accountServer(_ id: String, _ address: String) -> AccountServer {
        AccountServer(
            id: id,
            name: id,
            owned: true,
            addresses: [address],
            accessToken: "server-token",
        )
    }

    func testStartsOnTheTypes_andTheBackgroundFollowsTheFocusedOne() async throws {
        let screen = Setup().open()
        XCTAssertEqual(screen.current, ServerAddState(background: .jellyfin, panel: .chooseType))
        screen.send(.typeHovered(.plex))
        try await screen.state { $0.background == .plex }
    }

    func testJellyfinWithNothingFound_goesToTheAddress() async throws {
        let screen = Setup().open()
        screen.send(.typePicked(.jellyfin))
        try await screen.state { $0.panel == .enterAddress(.jellyfin, address: "", error: nil) }
    }

    func testFoundServersAreListed_andPickingOneConnects() async throws {
        let setup = Setup()
        let found = DiscoveredServer(id: "den", name: "Den", address: denAddress)
        setup.jellyfin.found = [found]
        let screen = setup.open()
        screen.send(.typePicked(.jellyfin))
        try await screen.state { $0.panel == .serversFound(.jellyfin, servers: [found]) }
        screen.send(.serverPicked(found))
        try await screen.state { $0.panel.passwordState?.serverName == "Den" }
        XCTAssertEqual(setup.jellyfin.connected, [denAddress])
    }

    func testAFailedConnectStaysOnTheAddressWithTheReason_thenConnectWorks() async throws {
        let setup = Setup()
        setup.jellyfin.connectError = .unreachable(address: denAddress)
        let screen = setup.open()
        try await toAddress(screen, address: " media.example/ ")
        let failed = try await screen.state { $0.panel.addressError != nil }
        XCTAssertEqual(
            failed.panel,
            .enterAddress(.jellyfin, address: denAddress, error: "Couldn't reach \(denAddress)"),
        )
        setup.jellyfin.connectError = nil
        screen.send(.connectClicked)
        try await screen.state { $0.panel.passwordState != nil }
        XCTAssertEqual(setup.jellyfin.connected, [denAddress, denAddress])
    }

    func testTheGearOpensSettings() async throws {
        let screen = Setup().open()
        screen.send(.settingsClicked)
        try await screen.settle(until: { !screen.navigator.calls.isEmpty })
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(Settings()))])
    }

    func testAnEmptyAddressDoesNothing() async throws {
        let setup = Setup()
        let screen = setup.open()
        try await toAddress(screen, address: "   ")
        try await screen.settle()
        XCTAssertEqual(setup.jellyfin.connected, [])
    }

    func testAWrongPasswordIsShown_thenTheRightOneSavesAndGoesHome() async throws {
        let setup = Setup()
        let screen = setup.open()
        try await toPassword(screen)
        signIn(screen, "wrong")
        let refused = try await screen.state { $0.panel.passwordState?.error != nil }
        XCTAssertEqual(
            refused.panel.passwordState,
            SignInPasswordPanelState(
                serverName: "Den",
                name: "Ana",
                password: "wrong",
                error: "Wrong name or password",
            ),
        )
        screen.send(.passwordChanged("secret"))
        try await screen.state { $0.panel.passwordState?.error == nil }
        screen.send(.signInClicked)
        try await screen.state { $0.panel.passwordState?.busy == true }
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.store.savedServers, [denAddress])
        XCTAssertEqual(setup.store.savedTokens, ["token-password"])
        XCTAssertEqual(setup.signIns.started.map(\.session.accessToken), ["token-password"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testHomeOpensABeatAfterSigningIn() async throws {
        let setup = Setup()
        let screen = setup.open()
        try await toPassword(screen)
        signIn(screen, "secret")
        try await screen.settle(until: { setup.signIns.started.count == 1 })
        XCTAssertEqual(setup.signIns.started.count, 1)
        XCTAssertEqual(screen.navigator.calls, [])
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testABlankNameIsNotSent() async throws {
        let screen = Setup().open()
        try await toPassword(screen)
        screen.send(.passwordChanged("secret"))
        screen.send(.signInClicked)
        try await screen.settle()
        XCTAssertEqual(screen.panel.passwordState?.busy, false)
    }

    func testOnATv_jellyfinStartsWithQuickConnect_waits_andIsApproved() async throws {
        let setup = Setup()
        let screen = setup.open()
        screen.send(.shownOn(.tv))
        try await toAddress(screen)
        let waiting = try await screen.state { $0.panel.codeState?.code != nil }
        XCTAssertEqual(waiting.panel.codeState?.code, "CODE1")
        XCTAssertEqual(waiting.panel.codeState?.offersPassword, true)
        try await screen.settle(until: { setup.jellyfin.checks > 1 })
        XCTAssertGreaterThan(setup.jellyfin.checks, 1)
        XCTAssertEqual(screen.navigator.calls, [])
        setup.jellyfin.approved = true
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.store.savedTokens, ["token-code"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testSwitchingBetweenPasswordAndQuickConnect_andPollingStops() async throws {
        let setup = Setup()
        let screen = setup.open()
        try await toPassword(screen)
        XCTAssertEqual(setup.jellyfin.startedCodes, 0)
        screen.send(.methodPicked(.quickConnect))
        try await screen.state { $0.panel.codeState?.code == "CODE1" }
        screen.send(.methodPicked(.password))
        try await screen.state { $0.panel.passwordState != nil }
        try await screen.settle()
        let checks = setup.jellyfin.checks
        try await screen.settle()
        XCTAssertEqual(setup.jellyfin.checks, checks)
    }

    func testAnExpiredCode_offersANewOne() async throws {
        let setup = Setup()
        let screen = setup.open()
        setup.jellyfin.checkErrors = [.notFound()]
        screen.send(.shownOn(.tv))
        try await toAddress(screen)
        let expired = try await screen.state { $0.panel.codeState?.error != nil }
        XCTAssertEqual(expired.panel.codeState?.error, "The code expired")
        screen.send(.newCodeClicked)
        try await screen.state {
            $0.panel.codeState?.code == "CODE2" && $0.panel.codeState?.error == nil
        }
    }

    func testQuickConnectRefused_isShownWithTheCode_andAPasswordStillWorks() async throws {
        let setup = Setup()
        let screen = setup.open()
        setup.jellyfin.startError = .unauthorized
        screen.send(.shownOn(.tv))
        try await toAddress(screen)
        try await screen.state { $0.panel.codeState?.error != nil }
        screen.send(.methodPicked(.password))
        try await screen.state { $0.panel.passwordState != nil }
    }

    func testPlex_codeThenApproved_oneServerGoesStraightOn() async throws {
        let setup = Setup()
        setup.plex.accountServerList = [accountServer("den", denAddress)]
        let screen = setup.open()
        screen.send(.typePicked(.plex))
        let code = try await screen.state { $0.panel.codeState != nil }
        XCTAssertEqual(code.panel.codeState?.serverName, "Plex")
        XCTAssertEqual(code.panel.codeState?.url, "https://plex.tv/link")
        XCTAssertEqual(code.panel.codeState?.offersPassword, false)
        setup.plex.approved = true
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.plex.connectedServers, ["den"])
        XCTAssertEqual(setup.store.savedTokens, ["token-den"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    private let allThree = ["den", "office", "attic"]

    /// Signed in to a Plex account with three servers, on their list.
    private func toList(_ setup: Setup, ids: [String]? = nil) async throws -> PresenterTester {
        setup.plex.accountServerList = (ids ?? allThree)
            .map { accountServer($0, "http://\($0).media.example") }
        setup.plex.approved = true
        let screen = setup.open()
        screen.send(.typePicked(.plex))
        try await screen.state { $0.panel.ticked != nil }
        return screen
    }

    private func toggle(_ screen: PresenterTester, _ id: String) {
        screen.send(
            .serverToggled(
                DiscoveredServer(id: id, name: id, address: "http://\(id).media.example")
            )
        )
    }

    func testPlex_severalServersShowTheList_allTicked() async throws {
        let setup = Setup()
        let screen = try await toList(setup)
        XCTAssertEqual(screen.panel.accountServers?.map(\.id), allThree)
        XCTAssertEqual(screen.panel.ticked, Set(allThree))
        XCTAssertEqual(screen.panel.listError, nil)
        XCTAssertEqual(setup.plex.connectedServers, [])
    }

    func testPlex_aTickGoesOffAndOnAgain() async throws {
        let screen = try await toList(Setup())
        toggle(screen, "office")
        try await screen.state { $0.panel.ticked == ["den", "attic"] }
        toggle(screen, "office")
        try await screen.state { $0.panel.ticked == Set(allThree) }
    }

    func testPlex_withNothingTicked_connectDoesNothing() async throws {
        let setup = Setup()
        let screen = try await toList(setup)
        for one in allThree { toggle(screen, one) }
        try await screen.state { $0.panel.ticked == [] }
        screen.send(.connectSelectedClicked)
        try await screen.settle()
        XCTAssertEqual(screen.panel.ticked, [])
        XCTAssertEqual(setup.plex.connectedServers, [])
    }

    func testPlex_connectSavesEveryTickedServer_andTheFirstIsActive() async throws {
        let setup = Setup()
        let screen = try await toList(setup)
        screen.send(.connectSelectedClicked)
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.plex.connectedServers, allThree)
        // Saved from last to first: the first is the one left active.
        XCTAssertEqual(setup.store.savedTokens, ["token-attic", "token-office", "token-den"])
        XCTAssertEqual(
            setup.signIns.started.map(\.session.accessToken),
            ["token-attic", "token-office", "token-den"],
        )
        XCTAssertEqual(setup.signIns.started.last?.session.baseUrl, "http://den.media.example")
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testPlex_onlyTheTickedServersAreConnected() async throws {
        let setup = Setup()
        let screen = try await toList(setup)
        toggle(screen, "den")
        screen.send(.connectSelectedClicked)
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.plex.connectedServers, ["office", "attic"])
        XCTAssertEqual(setup.signIns.started.last?.session.accessToken, "token-office")
    }

    func testPlex_progressNamesEachServer_andBackReturnsToTheList() async throws {
        let setup = Setup()
        let screen = try await toList(setup)
        toggle(screen, "office")
        setup.plex.holdsConnects = true
        screen.send(.connectSelectedClicked)
        try await screen.state { $0.panel == .connecting(.plex, name: "den (1 of 2)") }
        screen.send(.backPressed)
        try await screen.state { $0.panel.ticked == ["den", "attic"] }
        setup.plex.release()
        try await screen.settle()
        XCTAssertEqual(screen.panel.ticked, ["den", "attic"])
        XCTAssertEqual(setup.plex.connectedServers, ["den"])
        XCTAssertEqual(setup.store.savedServers, [])
        screen.send(.backPressed)
        try await screen.state { $0.panel == .chooseType }
    }

    func testPlex_oneFailsAndTheRestGoOn_andItIsSaid() async throws {
        let setup = Setup()
        setup.plex.unreachableServers = ["den"]
        let screen = try await toList(setup)
        screen.send(.connectSelectedClicked)
        let done = try await screen.state {
            if case .connectedPartly = $0.panel { true } else { false }
        }
        XCTAssertEqual(
            done.panel,
            .connectedPartly(.plex, name: "office", notice: "Couldn't reach den"),
        )
        XCTAssertEqual(setup.plex.connectedServers, allThree)
        XCTAssertEqual(setup.store.savedTokens, ["token-attic", "token-office"])
        // The notice stays up longer than the usual beat.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(screen.navigator.calls, [])
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testPlex_allFail_returnsToTheListWithTheTicksKept() async throws {
        let setup = Setup()
        setup.plex.unreachableServers = Set(allThree)
        let screen = try await toList(setup)
        toggle(screen, "attic")
        screen.send(.connectSelectedClicked)
        let failed = try await screen.state { $0.panel.listError != nil }
        XCTAssertEqual(failed.panel.listError, "Couldn't reach den and office")
        XCTAssertEqual(failed.panel.ticked, ["den", "office"])
        XCTAssertEqual(setup.store.savedServers, [])
        XCTAssertEqual(screen.navigator.calls, [])
        toggle(screen, "attic")
        try await screen.state { $0.panel.ticked == Set(allThree) && $0.panel.listError == nil }
    }

    func testPlex_aSaveThatFails_leavesTheNextOneActive_andIsSaid() async throws {
        let setup = Setup()
        setup.store.unsavable = ["http://den.media.example"]
        let screen = try await toList(setup)
        screen.send(.connectSelectedClicked)
        let done = try await screen.state {
            if case .connectedPartly = $0.panel { true } else { false }
        }
        XCTAssertEqual(
            done.panel,
            .connectedPartly(.plex, name: "office", notice: "Couldn't save den"),
        )
        XCTAssertEqual(setup.signIns.started.last?.session.accessToken, "token-office")
    }

    func testPlex_nothingCanBeSaved_returnsToTheList() async throws {
        let setup = Setup()
        setup.store.unsavable = Set(allThree.map { "http://\($0).media.example" })
        let screen = try await toList(setup)
        screen.send(.connectSelectedClicked)
        let failed = try await screen.state { $0.panel.listError != nil }
        XCTAssertEqual(failed.panel.listError, "Couldn't save the sign-in")
        XCTAssertEqual(failed.panel.ticked, Set(allThree))
        XCTAssertEqual(setup.signIns.started.count, 0)
    }

    func testPlex_enterAnAddressFromTheList_usesTheAccount() async throws {
        let setup = Setup()
        let screen = try await toList(setup)
        screen.send(.enterAddressClicked)
        try await screen.state { $0.panel.isEnterAddress }
        screen.send(.addressChanged("media.example"))
        screen.send(.connectClicked)
        try await screen.settle(until: { setup.store.savedTokens == ["token-code"] })
        XCTAssertEqual(setup.plex.startedCodes, 1)
        XCTAssertEqual(setup.store.savedTokens, ["token-code"])
    }

    func testAddingAPlexUser_toAServerTheAccountDoesNotList_picksJustOne() async throws {
        let setup = Setup()
        setup.store.known = [saved(.plex, "http://gone.media.example")]
        setup.plex.accountServerList = [
            accountServer("den", denAddress),
            accountServer("office", "http://office.media.example"),
        ]
        setup.plex.approved = true
        let screen = setup.open(baseUrl: "http://gone.media.example")
        let list = try await screen.state {
            if case .serversFound = $0.panel { true } else { false }
        }
        guard case .serversFound(_, let servers) = list.panel else {
            return XCTFail("No found servers in the panel")
        }
        screen.send(.serverPicked(servers[1]))
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.plex.connectedServers, ["office"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testDiscoveredServersAreStillPickedOneAtATime() async throws {
        let setup = Setup()
        let found = [
            DiscoveredServer(id: "den", name: "Den", address: denAddress),
            DiscoveredServer(id: "office", name: "Office", address: "http://office.media.example"),
        ]
        setup.jellyfin.found = found
        let screen = setup.open()
        screen.send(.typePicked(.jellyfin))
        try await screen.state { $0.panel == .serversFound(.jellyfin, servers: found) }
        screen.send(.serverToggled(found[0]))
        screen.send(.connectSelectedClicked)
        try await screen.settle()
        XCTAssertEqual(screen.panel, .serversFound(.jellyfin, servers: found))
        screen.send(.serverPicked(found[1]))
        try await screen.state { $0.panel.passwordState != nil }
        XCTAssertEqual(setup.jellyfin.connected, ["http://office.media.example"])
    }

    func testPlex_anAddressTypedAfterTheList_usesTheAccountWithoutASecondCode() async throws {
        let setup = Setup()
        setup.plex.approved = true
        let screen = setup.open()
        screen.send(.typePicked(.plex))
        try await screen.state { $0.panel.addressError == "No servers on this Plex account" }
        screen.send(.addressChanged("media.example"))
        screen.send(.connectClicked)
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.plex.startedCodes, 1)
        XCTAssertEqual(setup.store.savedTokens, ["token-code"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testAddingAUserToASavedServer_opensOnSignIn_andBackLeaves() async throws {
        let setup = Setup()
        setup.store.known = [saved(.jellyfin, denAddress)]
        let screen = setup.open(baseUrl: denAddress)
        XCTAssertEqual(screen.panel, .connecting(nil, name: denAddress))
        try await screen.state { $0.panel.passwordState != nil }
        screen.send(.backPressed)
        try await screen.settle(until: { !screen.navigator.calls.isEmpty })
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testAddingAPlexUser_picksTheSavedServerAmongTheAccounts() async throws {
        let setup = Setup()
        setup.store.known = [saved(.plex, "http://office.media.example")]
        setup.plex.accountServerList = [
            accountServer("den", denAddress),
            accountServer("office", "http://office.media.example/"),
        ]
        setup.plex.approved = true
        let screen = setup.open(baseUrl: "http://office.media.example")
        try await screen.state { $0.background == .plex }
        try await screen.settle(until: { screen.navigator.calls == [home] })
        XCTAssertEqual(setup.plex.connectedServers, ["office"])
        XCTAssertEqual(screen.navigator.calls, [home])
    }

    func testADeepLinkToAServerThatIsNotSaved_staysOnTheTypes() async throws {
        let screen = Setup().open(baseUrl: denAddress)
        try await screen.state { $0.panel == .chooseType }
        screen.send(.typePicked(.jellyfin))
        try await screen.state { $0.panel.isEnterAddress }
        screen.send(.backPressed)
        try await screen.state { $0.panel == .chooseType }
        XCTAssertEqual(screen.navigator.calls, [])
    }

    func testBackStepsThroughThePanels_thenLeaves() async throws {
        let setup = Setup()
        let screen = setup.open()
        try await toPassword(screen)
        screen.send(.backPressed)
        try await screen.state {
            $0.panel == .enterAddress(.jellyfin, address: denAddress, error: nil)
        }
        screen.send(.backPressed)
        try await screen.state { $0.panel == .chooseType }
        XCTAssertEqual(screen.navigator.calls, [])
        screen.send(.backPressed)
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testBackFromThePlexCode_goesToTheTypes() async throws {
        let screen = Setup().open()
        screen.send(.typePicked(.plex))
        try await screen.state { $0.panel.codeState != nil }
        screen.send(.backPressed)
        try await screen.state { $0.panel == .chooseType }
    }

    func testALatePollAnswerAfterBackIsIgnored() async throws {
        let setup = Setup()
        setup.jellyfin.holdsChecks = true
        setup.jellyfin.approved = true
        let screen = setup.open()
        screen.send(.shownOn(.tv))
        try await toAddress(screen)
        try await screen.state { $0.panel.codeState != nil }
        try await screen.settle(until: { setup.jellyfin.checks == 1 })
        XCTAssertEqual(setup.jellyfin.checks, 1)
        screen.send(.backPressed)
        setup.jellyfin.release()  // answers at once, before anything is recomposed
        try await screen.settle()
        XCTAssertEqual(screen.panel, .enterAddress(.jellyfin, address: denAddress, error: nil))
        XCTAssertEqual(setup.signIns.started.count, 0)
        XCTAssertEqual(setup.store.savedServers, [])
    }
}
