/// The terminal's forms: a window too narrow for two panels side by side, and one wide enough. A
/// screen with a layout for each has a file in a folder `narrow` and one in `wide`, and its chooser
/// is written by the screen-fallback plugin (`screen-fallback.json`).
public enum WindowForm: Sendable {
    case narrow, wide

    /// Narrower than this many columns is narrow.
    public static let wideFrom = 70

    public init(columns: Int) {
        self = columns >= Self.wideFrom ? .wide : .narrow
    }
}
