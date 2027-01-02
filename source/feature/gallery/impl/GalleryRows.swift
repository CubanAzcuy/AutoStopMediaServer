import CoreUILogic

/// How many buttons the gallery's list puts on a row in the TV style: four as in the Kotlin app,
/// three in a narrower window.
public func galleryButtonsPerRow(window: WindowClass) -> Int {
    window == .expanded ? 4 : 3
}

/// `items` in rows of `size`, the last one shorter.
public func galleryRows<Item>(_ items: [Item], of size: Int) -> [[Item]] {
    stride(from: 0, to: items.count, by: max(size, 1))
        .map { start in Array(items[start..<min(start + max(size, 1), items.count)]) }
}
