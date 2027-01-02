/// Which server addresses can be reached from where the app runs. Each platform's start says which
/// (`source/app/<platform>`).
public protocol ServerAddressRules: Sendable {
    /// Why `address` (a whole one, with its scheme) can't be reached, in words for the screen; nil
    /// when it can be tried.
    func refusal(for address: String) -> String?

    /// Why connecting to an address failed with `error`, in words for the screen.
    func explanation(of error: ApiError) -> String
}

extension ServerAddressRules {
    public func explanation(of error: ApiError) -> String { error.message }
}

/// An app of its own can try every address.
public struct EveryServerAddress: ServerAddressRules {
    public init() {}

    public func refusal(for address: String) -> String? { nil }
}

/// A page may call less: one loaded over https can't call an http:// server, and the browser says
/// no more than that the call failed.
public struct PageServerAddresses: ServerAddressRules {
    private let isHttpsPage: Bool
    private let redirectCause: String

    /// `redirectCause`: the words the HTTP client fails with where it may not follow a redirect.
    public init(isHttpsPage: Bool, redirectCause: String) {
        self.isHttpsPage = isHttpsPage
        self.redirectCause = redirectCause
    }

    public func refusal(for address: String) -> String? {
        guard isHttpsPage, address.lowercased().hasPrefix("http://") else { return nil }
        return
            """
            This page is https, and a browser won't let it call an http:// server. Type the \
            server's https:// address, or open this app over http.
            """
    }

    /// A page follows no redirect with a login, and isn't told of every one: some look like a
    /// server that can't be reached.
    public func explanation(of error: ApiError) -> String {
        guard case .unreachable(let address, let cause) = error else { return error.message }
        if cause == redirectCause {
            return
                """
                \(address ?? "That address") redirects to another address. Enter the final \
                address, the one your browser ends up on.
                """
        }
        return
            """
            \(error.message). If that address redirects (from http to https, or to a longer \
            path), enter the final address.\u{20}
            """
                + """
                The browser or the computer may also be blocking your home network: try the \
                address in a new tab.
                """
    }
}
