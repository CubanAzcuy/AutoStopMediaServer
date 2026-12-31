// The app in a browser.
import SharedApp
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformWebBrowser
import SwiftMultiplatformNavigationUI

let component = MainActor.assumeIsolated { AppComponent() }
let names = routeNames()
runWebApp { CompositionLocalProvider(LocalKeyAddresses.provides(names)) { App(component) } }
