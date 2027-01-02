import SwiftMultiplatformRuntime

/// The keyboard's letters, for the list in front under the shell (type-ahead). The shell hears
/// every key press, wherever the focus is in it, and hands it here; the list that is showing says
/// what to do with it.
public final class ListKeys {
    private var owner: AnyObject?
    private var handler: ((_ character: Character, _ command: Bool, _ otherModifier: Bool) -> Bool)?

    public init() {}

    public func listen(
        _ owner: AnyObject,
        _ handler:
            @escaping (_ character: Character, _ command: Bool, _ otherModifier: Bool) -> Bool,
    ) {
        self.owner = owner
        self.handler = handler
    }

    /// Only `owner`'s own: the next list may be listening already.
    public func stopListening(_ owner: AnyObject) {
        guard self.owner === owner else { return }
        self.owner = nil
        handler = nil
    }

    /// Whether the key was used.
    public func pressed(_ character: Character, command: Bool, otherModifier: Bool) -> Bool {
        handler?(character, command, otherModifier) ?? false
    }
}

/// One `ListKeys` is itself and no other: an effect can be keyed by it.
extension ListKeys: Hashable {
    public static func == (left: ListKeys, right: ListKeys) -> Bool { left === right }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

public let LocalListKeys = compositionLocalOf { ListKeys() }
