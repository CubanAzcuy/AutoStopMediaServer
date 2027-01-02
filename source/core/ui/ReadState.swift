import SwiftMultiplatformRuntime

/// A state to read and not to write, as Compose's `State<T>`: handed down in place of the
/// `MutableState`, so that what reads it while drawing still reads it then.
public struct ReadState<Value>: Equatable {
    private let source: MutableState<Value>

    public var value: Value { source.value }

    public init(_ source: MutableState<Value>) { self.source = source }

    public static func == (left: ReadState, right: ReadState) -> Bool {
        left.source === right.source
    }
}

extension MutableState {
    /// This state, for a reader.
    public var readOnly: ReadState<T> { ReadState(self) }
}
