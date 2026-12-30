// The app in a browser.
import SharedApp
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import SwiftMultiplatformWebBrowser

let component = MainActor.assumeIsolated { AppComponent() }
runWebApp { App(component) }
