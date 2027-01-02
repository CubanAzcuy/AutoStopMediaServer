import SafeDI

/// Short messages that come and go by themselves. A presenter is given one and fires it, as it does
/// with the navigator:
///
///     toaster.show("added to history")
///
/// Nothing of it is in a screen's state, so there is nothing to take away afterwards. There is one
/// for the app, and `ToastHost` at its root shows what comes, whichever screen is open by then.
/// Main thread only.
@Instantiable
public final class Toaster: Instantiable {
    private var host: (id: Int, show: (String) -> Void)?
    private var hosts = 0
    /// Fired while there is no host, as when Android makes the activity again. Only the last one:
    /// older news is no news.
    private var waiting: String?

    public init() {}

    public func show(_ text: String) { if let host { host.show(text) } else { waiting = text } }

    /// Whoever shows the messages, one at a time: the last to attach. Call what it returns to stop.
    public func attach(_ show: @escaping (String) -> Void) -> () -> Void {
        hosts += 1
        let id = hosts
        host = (id, show)
        if let waiting { show(waiting) }
        waiting = nil
        return { [weak self] in if self?.host?.id == id { self?.host = nil } }
    }
}
