import CoreNavigation
import CoreTerminalUI
import SwiftMultiplatformNavigation

/// The navigator of one screen. A key the terminal has a screen for goes on the stack; any other is
/// answered with a notice, so a presenter that opens Settings does no harm. `refusal`: why a key
/// can't open now (no player installed), or nil.
final class EntryNavigator: Navigator {
    private let backStack: TerminalBackStack
    private let entry: StackEntry
    private let notices: TerminalNotices
    private let refusal: (any NavKey) -> String?

    init(
        _ backStack: TerminalBackStack,
        entry: StackEntry,
        notices: TerminalNotices,
        refusal: @escaping (any NavKey) -> String? = { _ in nil },
    ) {
        self.backStack = backStack
        self.entry = entry
        self.notices = notices
        self.refusal = refusal
    }

    private func notice(for key: any NavKey) -> String? { noticeInsteadOf(key) ?? refusal(key) }

    func push(_ destination: any NavKey) {
        if let notice = notice(for: destination) {
            notices.show(notice)
        } else {
            backStack.push(destination)
        }
    }

    func showBeside(_ destination: any NavKey) {}

    func goTo(_ root: any NavKey, above: [any NavKey]) {
        if let notice = notice(for: root) {
            notices.show(notice)
            return
        }
        backStack.setKeys([root] + above.filter { notice(for: $0) == nil })
    }

    func back() { backStack.remove(entry) }
}
