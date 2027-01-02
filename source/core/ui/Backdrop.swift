import SwiftMultiplatform
import SwiftMultiplatformRuntime
import TileCore
import TileUI

/// The size of the picture the colours are taken from.
private let sampledWidth = 96
private let sampledHeight = 54

/// The title in focus: its id, and the picture to take colours from.
public struct FocusedItem: Equatable, Sendable {
    public let id: String
    public let imageUrl: String?

    public init(id: String, imageUrl: String?) {
        self.id = id
        self.imageUrl = imageUrl
    }
}

/// Which title is in focus, and its colours, so the background can follow. One for the app,
/// provided as `LocalBackdrop`; `BackdropBackground` watches it. Used on the main thread.
public final class Backdrop: @unchecked Sendable {
    /// How long focus must stay on one title before the background follows it.
    private static let settle: UInt64 = 200_000_000

    /// Each picture's colours once worked out. By its address, not the title's id: two servers can
    /// use the same ids.
    public let cache = BackdropColorCache()

    let focused = mutableStateOf(nil as FocusedItem?)
    /// The colours to show; nil: the default background.
    let colors = mutableStateOf(nil as PictureColors?)

    public init() {}

    /// The colours showing now; nil: the default background's.
    public var shown: PictureColors? { colors.value }

    /// A title got focus. Only records it.
    public func focus(id: String, imageUrl: String?) {
        focused.value = FocusedItem(id: id, imageUrl: imageUrl)
    }

    /// Back to the default background.
    public func clear() { focused.value = nil }

    /// Waits for focus to settle, then shows the title's colours. Cancelled when focus moves on.
    @MainActor
    func watch(_ item: FocusedItem?) async {
        try? await Task.sleep(nanoseconds: Self.settle)
        if Task.isCancelled { return }
        guard let item else {
            colors.value = nil
            return
        }
        guard let url = item.imageUrl else { return }  // no picture: keep what's showing
        if let known = cache[url] {
            colors.value = known
            return
        }
        // 25 colours don't need more pixels; Tile reads its disk cache if a card already showed
        // this address.
        let request = ImageRequest(urlString: url).resized(.fixed(sampledWidth, sampledHeight))
        let result = await SingletonImageLoader.get().execute(request)
        guard !Task.isCancelled, let bitmap = result.success?.image.toSwiftMultiplatformBitmap()
        else { return }
        let found = await Task.detached { bitmap.sampleColors() }.value
        cache[url] = found
        if !Task.isCancelled { colors.value = found }
    }
}

public let LocalBackdrop = staticCompositionLocalOf { nil as Backdrop? }

extension Modifier {
    /// On a title's card: the background follows its colours when it gets the focus, the pointer or
    /// a finger. It is left that way when they go, or it would flicker between cards. Does nothing
    /// without a `LocalBackdrop`.
    public __consuming func showsInBackdrop(
        id: String,
        imageUrl: String?,
        source: MutableInteractionSource,
        file: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column,
    ) -> Modifier {
        let backdrop = LocalBackdrop.current
        let lit = isLitOrPressed(source)
        // Only while lit: a card at rest starts no task as it scrolls in.
        if lit {
            LaunchedEffect(id, file: file, line: line, column: column) { _ in
                backdrop?.focus(id: id, imageUrl: imageUrl)
            }
        }
        return self
    }
}
