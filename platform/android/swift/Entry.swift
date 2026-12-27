import SwiftMultiplatform
import SharedApp

/// Android calls this when the app starts.
@_cdecl("compose_main")
public func composeMain() {
    let component = AppComponent()
    ComposeApp.setContent { App(component) }
}
