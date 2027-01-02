import CoreNavigation
import SwiftMultiplatformRuntime

/// Everything a screen shows. Only data: no closures, no colours or pictures, so two equal states
/// are `==`. `copy { $0.x = … }` gives the next one.
public protocol UiState: DataClass, Hashable {}
/// Everything a user does on a screen. Two of them can be compared, as in tests.
public protocol UiEvent: Equatable, Sendable {}

/// A presenter in the style of Slack's Circuit. `present` is composable: it keeps values, starts
/// effects, and returns the state with the sink for events. The route calls it where the screen is
/// drawn, so the two are one composition; tests run it alone (`presentHeadless`).
///
/// The presenter itself holds nothing but what it was made with. How long the rest lives is said
/// where it is made:
/// - while the screen is shown: `remember`, `StartedEffect`
/// - while the screen is on the back stack: `rememberRetained`; and in a new process too:
///   `rememberRetainedSaveable`
/// - as long as the app: a repository. What must not stop with the screen, such as saving, is
///   started there.
public protocol Presenter<State, Event> {
    associatedtype State: UiState
    associatedtype Event: UiEvent
    /// Marked `@Composable` where it is written.
    func present(navigator: any Navigator) -> Screen<State, Event>
}

/// The presenter for this screen, made when it opens.
@Composable
public func rememberPresenter<P: Presenter>(_ make: @escaping () -> P) -> P { remember { make() } }
