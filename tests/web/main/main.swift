// The app in a browser.
import SharedApp
import SwiftMultiplatform
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformWebBrowser

let component = MainActor.assumeIsolated { AppComponent() }
let names = routeNames()
runWebApp { CompositionLocalProvider(LocalKeyAddresses.provides(names)) { App(component) } }
