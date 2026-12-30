import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

public func runHourGlass() -> Never {
    runTerminal(fullscreen: true) { Text("Hour Glass") }
}
