/// Opens a web page in the user's browser.
public protocol LinkOpener: Sendable {
    /// Opens `url` (http or https only); false when it isn't one or nothing on this computer opens
    /// it.
    func open(_ url: String) -> Bool
}
