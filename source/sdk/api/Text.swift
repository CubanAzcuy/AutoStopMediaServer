/// Small text helpers, so this module needs no Foundation.
extension StringProtocol {
    /// Without the spaces and line ends at both ends.
    var trimmed: String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
