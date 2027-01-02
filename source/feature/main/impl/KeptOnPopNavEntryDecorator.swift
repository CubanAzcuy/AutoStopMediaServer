import SwiftMultiplatformNavigation

/// `inner`, without its clearing: an entry that leaves the stack keeps its state for when it is
/// back. For the shell's tabs, of which there are few; what `inner` keeps goes when the shell's
/// content for this sign-in does.
public final class KeptOnPopNavEntryDecorator: NavEntryDecorator {
    private let inner: any NavEntryDecorator

    public init(_ inner: any NavEntryDecorator) {
        self.inner = inner
    }

    public func decorate(_ entry: NavEntry, content: @escaping () -> Void) {
        inner.decorate(entry, content: content)
    }

    public func onPop(contentKey: String) {}
}
