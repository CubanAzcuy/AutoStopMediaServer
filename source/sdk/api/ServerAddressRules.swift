/// Which server addresses can be reached from where the app runs. Each platform's start says which (`source/app/<platform>`).
public protocol ServerAddressRules: Sendable {
    /// Why `address` (a whole one, with its scheme) can't be reached, in words for the screen; nil when it can be tried.
    func refusal(for address: String) -> String?
}

/// An app of its own can try every address.
public struct EveryServerAddress: ServerAddressRules {
    public init() {}

    public func refusal(for address: String) -> String? { nil }
}

/// A page may call less: one loaded over https can't call an http:// server, and the browser says no more than that the call failed.
public struct PageServerAddresses: ServerAddressRules {
    private let isHttpsPage: Bool

    public init(isHttpsPage: Bool) {
        self.isHttpsPage = isHttpsPage
    }

    public func refusal(for address: String) -> String? {
        guard isHttpsPage, address.lowercased().hasPrefix("http://") else { return nil }
        return "This page is https, and a browser won't let it call an http:// server. Type the server's https:// address, or open this app over http."
    }
}
