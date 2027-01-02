/// The words for an account's Trakt link, for the settings row, Parental controls and the code
/// panel.
public enum TraktText {
    public static let rowLabel = "Trakt"

    /// The row's second line: where the link stands, and what OK does.
    public static func rowDetail(_ link: TraktLink) -> String {
        switch link {
            case .unavailable: "Not set up in this build (needs trakt.clientId)"
            case .notLinked: "Track what's watched: OK links a Trakt account"
            case .starting, .waiting: "Linking…"
            case .linked(let username): "Linked as \(username): OK unlinks"
            case .failed(let message): "Couldn't link: \(message)"
        }
    }

    /// The code panel while linking; nil: no panel.
    public static func panel(_ link: TraktLink) -> Panel? {
        switch link {
            case .starting: Panel(title: "Link Trakt", message: "Asking Trakt for a code…")
            case .waiting(let userCode, let url):
                Panel(
                    title: "Link Trakt",
                    message:
                        "On your phone, go to \(withoutScheme(url)) (or scan the code) and enter:",
                    code: userCode,
                    url: url,
                )
            case .failed(let message):
                Panel(title: "Link Trakt", message: "Couldn't link: \(message)", failed: true)
            case .unavailable, .notLinked, .linked: nil
        }
    }

    private static func withoutScheme(_ url: String) -> String {
        url.hasPrefix("https://") ? String(url.dropFirst("https://".count)) : url
    }

    /// The code panel: words, the code and its page. Its button cancels, or after it `failed` tries
    /// again.
    public struct Panel: Hashable, Sendable {
        public var title: String
        public var message: String
        public var code: String?
        public var url: String?
        public var failed: Bool

        public init(
            title: String,
            message: String,
            code: String? = nil,
            url: String? = nil,
            failed: Bool = false,
        ) {
            self.title = title
            self.message = message
            self.code = code
            self.url = url
            self.failed = failed
        }
    }
}
