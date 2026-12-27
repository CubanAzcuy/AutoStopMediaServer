import CoreNavigation
import FeatureAccountsApi
import FeatureHomeApi
import FeatureLibraryApi
import FeatureMainApi
@testable import FeatureMainImpl
import SwiftMultiplatformNavigation
import XCTest

final class ShellNavigatorTests: XCTestCase {
    private let stack = NavBackStack(initial: [AnyNavKey(Home())])
    private let outer = RecordingNavigator()

    private func shell(_ onTitle: @escaping (any NavKey) -> Void = { _ in }) -> ShellNavigator {
        ShellNavigator(inner: stack, outer: outer, onOpenTitle: onTitle)
    }

    func testTabsReplaceTheShellStackWithoutHistory() {
        shell().goTo(Movies())
        XCTAssertEqual(stack.keys, [AnyNavKey(Movies())])
        XCTAssertEqual(outer.calls, [])
    }

    func testOtherDestinationsGoToTheAppStack() {
        shell().push(Accounts())
        shell().goTo(Accounts(), above: [Home()])
        XCTAssertEqual(outer.calls, [.push(AnyNavKey(Accounts())), .goTo([AnyNavKey(Accounts()), AnyNavKey(Home())])])
        XCTAssertEqual(stack.keys, [AnyNavKey(Home())])
    }

    func testBackPopsTheShellThenLeavesMain() {
        let navigator = shell()
        navigator.push(Movies())
        navigator.back()
        XCTAssertEqual(stack.keys, [AnyNavKey(Home())])
        XCTAssertEqual(outer.calls, [])
        navigator.back()
        XCTAssertEqual(outer.calls, [.back])
    }

    func testAnOpenedTitleGoesToTheCallback_andNowhereElse() {
        var opened: [AnyNavKey] = []
        let navigator = shell { opened.append(AnyNavKey($0)) }
        navigator.push(TitleDetails(itemId: "1"))
        navigator.push(TitlePlayer(itemId: "2", startMs: 5))
        XCTAssertEqual(opened, [AnyNavKey(TitleDetails(itemId: "1")), AnyNavKey(TitlePlayer(itemId: "2", startMs: 5))])
        XCTAssertEqual(outer.calls, [])
        XCTAssertEqual(stack.keys, [AnyNavKey(Home())])
    }

    func testEveryTabHasItsOwnKey() {
        for tab in MainTab.allCases { XCTAssertEqual(MainTab(key: AnyNavKey(tab.key)), tab) }
        XCTAssertNil(MainTab(key: AnyNavKey(Accounts())))
    }
}
