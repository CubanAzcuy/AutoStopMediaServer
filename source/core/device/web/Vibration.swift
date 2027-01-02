import JavaScriptKit

/// A short buzz, where the machine and the browser have one; nothing otherwise.
public func vibrate(milliseconds: Int) {
    guard let navigator = JSObject.global.navigator.object,
        let vibrate = navigator.vibrate.function
    else { return }
    _ = vibrate(this: navigator, milliseconds)
}
