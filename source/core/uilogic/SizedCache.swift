/// Values by key up to `maxCost` in all (bytes, say): past it the ones used longest ago are
/// dropped. Android's `LruCache`.
public struct SizedCache<Value> {
    private let maxCost: Int
    private var entries: [String: (value: Value, cost: Int)] = [:]
    /// The least recently used first.
    private var order: [String] = []
    private var total = 0

    public init(maxCost: Int) { self.maxCost = maxCost }

    public subscript(key: String) -> Value? {
        mutating get {
            guard let entry = entries[key] else { return nil }
            order.removeAll { $0 == key }
            order.append(key)
            return entry.value
        }
    }

    public mutating func insert(_ value: Value, for key: String, cost: Int) {
        remove(key)
        entries[key] = (value, cost)
        order.append(key)
        total += cost
        while total > maxCost, let oldest = order.first { remove(oldest) }
    }

    public mutating func removeAll() {
        entries = [:]
        order = []
        total = 0
    }

    private mutating func remove(_ key: String) {
        guard let entry = entries.removeValue(forKey: key) else { return }
        total -= entry.cost
        order.removeAll { $0 == key }
    }
}
