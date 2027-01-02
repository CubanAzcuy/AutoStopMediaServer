import SharedApp
import SwiftMultiplatform
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions,
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Everything the app is made of, once for the process.
@MainActor private let component = AppComponent()

/// The app's window. Since iOS 27 and macOS 27 an app without a scene doesn't start.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options: UIScene.ConnectionOptions,
    ) {
        guard let scene = scene as? UIWindowScene else { return }
        #if targetEnvironment(macCatalyst)
        // The screens draw up to the window's top: no title over them, only the window's buttons.
        // An empty unified toolbar makes the title bar as high as the app's top bar, with the
        // window's buttons in the middle of its height, as in Xcode and Safari: the app's bar then
        // stands on their line.
        scene.titlebar?.titleVisibility = .hidden
        scene.titlebar?.toolbar = NSToolbar(identifier: "main")
        scene.titlebar?.toolbarStyle = .unified
        #endif
        // The library's controller: status bar, home indicator and first responder follow what the
        // app's screens ask.
        let window = UIWindow(windowScene: scene)
        window.rootViewController = ComposeUIViewController { App(component) }
        window.makeKeyAndVisible()
        self.window = window
    }
}
