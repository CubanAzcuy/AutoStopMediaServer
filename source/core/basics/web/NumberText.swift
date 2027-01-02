// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import JavaScriptKit

/// `value` with `decimals` digits after the point ("1.50").
public func fixedNumberText(_ value: Double, decimals: Int) -> String {
    JSObject.global.Number.function!.new(value).toFixed!(decimals).string!
}
