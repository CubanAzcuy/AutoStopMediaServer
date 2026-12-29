import SwiftMultiplatformNavigation

/// Index of the UI component test screens.
public struct ComponentGallery: NavKey { public init() {} }

/// One component test screen. `id` is the demo's name, from the gallery's list.
public struct ComponentDemo: NavKey {
    public let id: String

    public init(id: String) { self.id = id }
}
