/// `value` with `decimals` digits after the point ("1.50").
public func fixedNumberText(_ value: Double, decimals: Int) -> String {
    String(format: "%.\(decimals)f", value)
}
