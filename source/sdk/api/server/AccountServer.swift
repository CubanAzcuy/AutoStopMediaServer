/// A server on the signed-in account (`SignInFlow.accountFirst`). `owned`: the user's own rather
/// than shared with them. `addresses` (best first) and `accessToken` are what connecting uses;
/// screens only need `name`.
public struct AccountServer: Hashable, Sendable {
    public var id: String
    public var name: String
    public var owned: Bool
    public var addresses: [String]
    public var accessToken: String

    public init(id: String, name: String, owned: Bool, addresses: [String], accessToken: String) {
        self.id = id
        self.name = name
        self.owned = owned
        self.addresses = addresses
        self.accessToken = accessToken
    }
}
