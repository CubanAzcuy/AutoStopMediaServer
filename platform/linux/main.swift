import SharedApp
import SwiftMultiplatform
import SwiftMultiplatformFoundation

// The window opens on the first screen; the tools draw all of them into pictures
// (source/app/linux/ShotScreens.swift).
let component = AppComponent()
ComposeLinux.main(
    title: "Hour Glass",
    state: WindowState(size: CGSize(width: 1100, height: 760)),
    screens: linuxScreens(component),
)
