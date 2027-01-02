// swiftlint:disable line_length - fixtures and expected output, as on the wire or screen
// Apple's web engine (Safari's) driven over stdin and stdout, for checks on a page: nothing is
// stored, and only this computer's own addresses are loaded. One JSON object a line in {id, op,
// tab, value}, one out {id, value | error}. Built by `webkit.ts`: swiftc driver.swift -o driver
import AppKit
import WebKit

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let store = WKWebsiteDataStore.nonPersistent()

/// What the page complains of, kept in the page for `errors` to read.
let hook = """
    window.__errors=[];const say=(...a)=>window.__errors.push(a.map(String).join(' '));
    addEventListener('error',e=>say('error',e.message));addEventListener('unhandledrejection',e=>say('rejection',e.reason));
    for(const k of ['error','warn']){const o=console[k];console[k]=(...a)=>{say(k,...a);o.apply(console,a)}}
    """

func out(_ object: [String: Any]) {
    // swiftlint:disable:next force_try - test set-up: a crash is a failure
    var line = try! JSONSerialization.data(withJSONObject: object)
    line.append(10)
    FileHandle.standardOutput.write(line)
}

func isLocal(_ url: URL?) -> Bool { url?.scheme == "about" || url?.host == "127.0.0.1" }

@MainActor final class Tabs: NSObject, WKNavigationDelegate {
    var views: [Int: (view: WKWebView, window: NSWindow)] = [:]

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async
        -> WKNavigationActionPolicy
    {
        isLocal(action.request.url) ? .allow : .cancel
    }

    func view(_ tab: Int) -> WKWebView {
        if let made = views[tab] { return made.view }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        // `driver click-to-play` refuses to start anything without a click, as a strict browser
        // does.
        configuration.mediaTypesRequiringUserActionForPlayback =
            CommandLine.arguments.contains("click-to-play")
            ? .all
            : CommandLine.arguments.contains("click-for-sound") ? .audio : []
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.userContentController.addUserScript(
            WKUserScript(source: hook, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        let view = WKWebView(
            frame: NSRect(x: 0, y: 0, width: 1280, height: 760),
            configuration: configuration,
        )
        view.navigationDelegate = self
        let window = NSWindow(
            contentRect: view.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        // Kept drawing behind other windows: a page draws no frames otherwise.
        let occlusion = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        if view.responds(to: occlusion) {
            typealias Set = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(view.method(for: occlusion), to: Set.self)(view, occlusion, false)
        }
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        views[tab] = (view, window)
        return view
    }

    func handle(_ line: String) async {
        guard
            let asked = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let id = asked["id"] as? Int, let op = asked["op"] as? String
        else { return }
        let tab = asked["tab"] as? Int ?? 0
        let value = asked["value"] as? String ?? ""
        do {
            switch op {
                case "load":
                    guard let url = URL(string: value), isLocal(url) else {
                        return out(["id": id, "error": "only 127.0.0.1"])
                    }
                    view(tab).load(URLRequest(url: url))
                    out(["id": id])
                case "eval":
                    let result = try await view(tab)
                        .evaluateJavaScript("JSON.stringify((\(value))) ?? 'null'")
                    out(["id": id, "value": result as? String ?? "null"])
                case "shot":
                    let image = try await view(tab).takeSnapshot(configuration: nil)
                    if let data = image.tiffRepresentation,
                        let png = NSBitmapImageRep(data: data)?
                            .representation(using: .png, properties: [:])
                    {
                        try png.write(to: URL(fileURLWithPath: value))
                    }
                    out(["id": id])
                case "close":
                    views.removeValue(forKey: tab)?.window.close()
                    out(["id": id])
                default:
                    out(["id": id, "error": "no such op"])
            }
        } catch {
            out([
                "id": id,
                "error":
                    "\((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error.localizedDescription)",
            ])
        }
    }
}

let tabs = MainActor.assumeIsolated { Tabs() }
// Ends with whoever started it: when its input closes.
Thread.detachNewThread {
    while let line = readLine() {
        Task { @MainActor in await tabs.handle(line) }
    }
    exit(0)
}
application.run()
