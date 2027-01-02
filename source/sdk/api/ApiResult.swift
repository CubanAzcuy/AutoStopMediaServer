/// What every server API call (ServerApi, LibraryApi) returns: either `content` (it worked) or
/// `error` (it didn't, and the `ApiError` says why). Calls never throw.
///
///     switch await sdk.connect(address: address) {
///     case .content(let server): showServer(server)
///     case .error(.unreachable): …
///     case .error(let error): showMessage(error.message)
///     }
public enum ApiResult<Value: Sendable>: Sendable {
    case content(Value)
    case error(ApiError)

    /// The value, or nil for an `error`.
    public var contentOrNil: Value? { if case .content(let value) = self { value } else { nil } }

    /// The error, or nil for `content`.
    public var errorOrNil: ApiError? { if case .error(let error) = self { error } else { nil } }

    /// The value, or throws the `ApiError`. Handy for a chain of calls inside one `do`.
    public func getOrThrow() throws -> Value {
        switch self {
            case .content(let value): return value
            case .error(let error): throw error
        }
    }

    @discardableResult
    public func onContent(_ action: (Value) -> Void) -> ApiResult<Value> {
        if case .content(let value) = self { action(value) }
        return self
    }

    @discardableResult
    public func onError(_ action: (ApiError) -> Void) -> ApiResult<Value> {
        if case .error(let error) = self { action(error) }
        return self
    }

    public func fold<Result>(onContent: (Value) -> Result, onError: (ApiError) -> Result) -> Result
    {
        switch self {
            case .content(let value): onContent(value)
            case .error(let error): onError(error)
        }
    }

    public func map<Mapped: Sendable>(_ transform: (Value) -> Mapped) -> ApiResult<Mapped> {
        switch self {
            case .content(let value): .content(transform(value))
            case .error(let error): .error(error)
        }
    }

    /// Runs `action` when this failed because the server rejected the token (401), then returns
    /// this unchanged. The signed-in APIs use it to end the session: `await
    /// call(…).onUnauthorized(onUnauthorized)`.
    public func onUnauthorized(_ action: () async -> Void) async -> ApiResult<Value> {
        if errorOrNil == .unauthorized { await action() }
        return self
    }

    /// Runs the next call only if this one worked: `await sdk.connect(address: a).then { server in
    /// await sdk.startSignIn(server: server) }`.
    public func then<Next: Sendable>(_ next: (Value) async -> ApiResult<Next>) async -> ApiResult<
        Next
    > {
        switch self {
            case .content(let value): await next(value)
            case .error(let error): .error(error)
        }
    }

    /// `then` for a next step that doesn't wait for anything.
    public func then<Next: Sendable>(_ next: (Value) -> ApiResult<Next>) -> ApiResult<Next> {
        switch self {
            case .content(let value): next(value)
            case .error(let error): .error(error)
        }
    }
}

extension ApiResult: Equatable where Value: Equatable {}
extension ApiResult: Hashable where Value: Hashable {}
