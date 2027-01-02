/// Each picture's colours once worked out, by a key that says which picture (its address). Past
/// `max` pictures the one used longest ago is dropped. Use it from the main thread, where the
/// backdrop reads it.
public final class BackdropColorCache {
    private let max: Int
    private var colors: [String: PictureColors] = [:]
    /// The least recently used first.
    private var order: [String] = []

    public init(max: Int = 500) { self.max = max }

    public subscript(id: String) -> PictureColors? {
        get {
            if colors[id] != nil { use(id) }
            return colors[id]
        }
        set {
            colors[id] = newValue
            if newValue == nil { order.removeAll { $0 == id } } else { use(id) }
            while order.count > max { colors[order.removeFirst()] = nil }
        }
    }

    private func use(_ id: String) {
        order.removeAll { $0 == id }
        order.append(id)
    }
}
