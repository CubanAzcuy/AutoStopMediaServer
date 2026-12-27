import SwiftMultiplatformFoundation
import SwiftMultiplatform
import SharedApp

// The window opens on the first screen; the tools draw all of them into pictures.
let component = AppComponent()
ComposeLinux.main(state: WindowState(size: CGSize(width: 1100, height: 760)),
                  screens: [("app", { App(component) })])
