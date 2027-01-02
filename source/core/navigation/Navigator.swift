import SwiftMultiplatformNavigation

/// Moves between screens. A presenter gets one in `present(navigator:)` and calls it when an event
/// means "go somewhere". Where to go is a key from a feature's `api` module, so a feature can open
/// another without knowing how it is made. Main thread only.
public protocol Navigator: AnyObject {
    /// Opens `destination`. Back returns to this screen.
    func push(_ destination: any NavKey)
    /// Opens `destination` only where it fits beside this screen, as on an iPad. On a phone it does
    /// nothing.
    func showBeside(_ destination: any NavKey)
    /// Replaces everything: `root` at the bottom, `above` on top of it in order.
    func goTo(_ root: any NavKey, above: [any NavKey])
    /// Leaves this screen. Does nothing on the first one.
    func back()
}

extension Navigator {
    public func goTo(_ root: any NavKey) { goTo(root, above: []) }
}

/// Writes down every call, for the tests of presenters.
public final class RecordingNavigator: Navigator {
    public enum Call: Hashable {
        case push(AnyNavKey)
        case showBeside(AnyNavKey)
        case goTo([AnyNavKey])
        case back
    }
    public private(set) var calls: [Call] = []

    public init() {}
    public func push(_ destination: any NavKey) { calls.append(.push(AnyNavKey(destination))) }
    public func showBeside(_ destination: any NavKey) {
        calls.append(.showBeside(AnyNavKey(destination)))
    }
    public func goTo(_ root: any NavKey, above: [any NavKey]) {
        calls.append(.goTo(([root] + above).map { AnyNavKey($0) }))
    }
    public func back() { calls.append(.back) }
}
