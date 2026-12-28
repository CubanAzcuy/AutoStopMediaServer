/// The keys of the outside services. A blank one turns that service off.
public struct CommonSenseKeys: Sendable {
    /// Apify's API token (the Kotlin build's `apify.token` in local.properties, or `APIFY_TOKEN`).
    public var apifyToken: String

    public init(apifyToken: String = "") {
        self.apifyToken = apifyToken
    }
}
