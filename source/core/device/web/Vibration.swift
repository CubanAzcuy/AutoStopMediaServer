// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import JavaScriptKit

/// A short buzz, where the machine and the browser have one; nothing otherwise.
public func vibrate(milliseconds: Int) {
    guard let navigator = JSObject.global.navigator.object, navigator.vibrate.function != nil else {
        return
    }
    _ = navigator.vibrate!(milliseconds)
}
