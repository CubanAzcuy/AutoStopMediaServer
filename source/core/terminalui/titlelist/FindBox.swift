/// The box at the bottom of a list. `onEnter`: Enter's own meaning in this list, true when it took
/// the key; else Enter opens or plays the row.
public struct FindBox {
    /// The panel's title: "Find", "Search".
    public var title: String
    public var text: String
    public var placeholder: String
    public var onChange: (String) -> Void
    public var onEnter: () -> Bool

    public init(
        title: String,
        text: String,
        placeholder: String,
        onChange: @escaping (String) -> Void,
        onEnter: @escaping () -> Bool = { false },
    ) {
        self.title = title
        self.text = text
        self.placeholder = placeholder
        self.onChange = onChange
        self.onEnter = onEnter
    }
}
