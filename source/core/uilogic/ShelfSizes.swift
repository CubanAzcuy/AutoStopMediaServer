/// A card's size in points.
public struct CardSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

/// A spotlight card in a window in the TV style: how much of the window's width it takes, and its
/// narrowest and widest.
private let spotlightWindowShare = 0.5
private let spotlightNarrowest = 411.0
private let spotlightWidest = 760.0

/// A looping row loops round from this many items. Fewer, and each card is there once: looping a
/// short row shows the same few cards again within the screen.
public let shelfLoopFrom = 11

/// The narrowest a poster of a grid gets in a window that isn't compact.
private let gridMinimumPoster = 150.0

/// A row loops only where a remote walks along it: a finger or a mouse reaches an end.
public func shelfLoops(device: DeviceKind, count: Int) -> Bool {
    device == .tv && count >= shelfLoopFrom
}

/// A shelf's poster, 2:3.
public func posterCardSize(device: DeviceKind, window: WindowClass) -> CardSize {
    if device == .tv { return CardSize(width: 80, height: 120) }
    // 0.6 of the TV's 80 by 120 would be too small to touch or read: a window uses the phone's
    // size, or a little more.
    return layoutStyle(device: device, window: window) == .phone
        ? CardSize(width: 110, height: 165) : CardSize(width: 120, height: 180)
}

/// A 16:9 card: continue watching, stills.
public func wideCardSize(device: DeviceKind, window: WindowClass) -> CardSize {
    if device == .tv { return CardSize(width: 200, height: 112.5) }
    return layoutStyle(device: device, window: window) == .phone
        ? CardSize(width: 208, height: 117) : CardSize(width: 224, height: 126)
}

/// A face on a cast and crew row.
public func personCardSize(device: DeviceKind) -> Double { device == .tv ? 100 : 76 }

/// A spotlight card: 685 by 400 on TV, and in the phone style as wide as the content between the
/// sides. In a window in the TV style it is half the window wide in the TV's shape, so a large
/// window gets a large card: never under 0.6 of the TV's, nor over 760 wide.
public func spotlightCardSize(device: DeviceKind, window: WindowClass, windowWidth: Double)
    -> CardSize
{
    if device == .tv { return CardSize(width: 685, height: 400) }
    if layoutStyle(device: device, window: window) == .phone {
        let width = max(windowWidth - 2 * sidePadding(device: device, window: window), 0)
        return CardSize(width: width, height: (width * 0.68).rounded())
    }
    let width = min(
        max((windowWidth * spotlightWindowShare).rounded(), spotlightNarrowest),
        spotlightWidest,
    )
    return CardSize(width: width, height: (width * 400 / 685).rounded())
}

/// The room between the posters of a grid.
public func posterGridGap(device: DeviceKind, window: WindowClass) -> Double {
    if device == .tv { return 20 }
    return layoutStyle(device: device, window: window) == .phone ? 10 : 16
}

/// How many posters go across a grid: 5 on TV, 3 in the phone style, else as many of at least 150
/// as fit between the sides.
public func posterGridColumns(device: DeviceKind, window: WindowClass, windowWidth: Double) -> Int {
    if device == .tv { return 5 }
    if layoutStyle(device: device, window: window) == .phone { return 3 }
    let gap = posterGridGap(device: device, window: window)
    let room = windowWidth - 2 * sidePadding(device: device, window: window)
    return max(3, Int((room + gap) / (gridMinimumPoster + gap)))
}
