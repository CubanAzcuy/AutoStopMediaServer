import SwiftMultiplatformRuntime

/// Everything a screen is given: what it shows, and where what the user does on it goes.
///
///     let screen = presenter.present(navigator: navigator)
///     Text(screen.state.title)
///     Button("Search") { screen.eventSink(.searchClicked) }
public struct Screen<State: UiState, Event: UiEvent>: Hashable {
    public let state: State
    public let eventSink: EventSink<Event>

    public init(_ state: State, _ eventSink: EventSink<Event>) {
        self.state = state
        self.eventSink = eventSink
    }
}

/// Call it like a function; the event is handled before it returns. Two are equal when they are the same one (Swift can't compare closures), so a
/// screen that didn't change isn't drawn again.
public final class EventSink<Event>: Hashable {
    fileprivate(set) var onEvent: (Event) -> Void

    public init(_ onEvent: @escaping (Event) -> Void) { self.onEvent = onEvent }

    public func callAsFunction(_ event: Event) { onEvent(event) }

    public static func == (a: EventSink, b: EventSink) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// The sink of a presenter: the same one each time, always with the latest `onEvent`.
public func rememberEventSink<Event>(file: StaticString = #fileID, line: UInt = #line, column: UInt = #column,
                                     _ onEvent: @escaping (Event) -> Void) -> EventSink<Event> {
    let sink = remember(file: file, line: line, column: column) { EventSink(onEvent) }
    SideEffect { sink.onEvent = onEvent }
    return sink
}
