import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The whole app, the same on every platform: it puts the features together. For now it shows the gallery of the reusable parts.
@Composable
public func App() {
    HourGlassTheme {
        if showsServerAddPreview { ServerAddPreview() } else { Gallery() }
    }
}
