import SwiftMultiplatform
import SharedApp
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// The app's window. Since iOS 27 and macOS 27 an app without a scene doesn't start.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        // The library's controller: status bar, home indicator and first responder follow what the app's screens ask.
        let window = UIWindow(windowScene: scene)
        window.rootViewController = ComposeUIViewController { App() }
        window.makeKeyAndVisible()
        self.window = window
    }
}
