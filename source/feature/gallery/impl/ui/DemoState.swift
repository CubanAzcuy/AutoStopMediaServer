/// How a demo's parts change its state: they hand the owner a function from the state as it is then
/// to the next one.
typealias Update<State> = (_ change: (State) -> State) -> Void

/// What a demo has been set to.
protocol DemoState: Equatable {}

extension DemoState {
    /// This state with `change` made to it.
    func with(_ change: (inout Self) -> Void) -> Self {
        var next = self
        change(&next)
        return next
    }
}
