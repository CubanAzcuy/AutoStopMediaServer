/// The bar of a title `positionMs` into `durationMs`, `cells` characters wide: what has played is
/// heavy. All light while the length is not known.
public func barText(_ positionMs: Int64, of durationMs: Int64, cells: Int) -> String {
    guard durationMs > 0, cells > 0 else { return String(repeating: "─", count: max(cells, 0)) }
    let done = Int(min(max(Double(positionMs) / Double(durationMs), 0), 1) * Double(cells))
    return String(repeating: "━", count: done) + String(repeating: "─", count: cells - done)
}
