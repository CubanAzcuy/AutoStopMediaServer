import CorePresenter
import SdkSession
import SwiftMultiplatformRuntime

/// The signed-in session, followed while the screen is shown; nil while nobody is (the shell sees
/// to that).
@Composable
public func rememberSignedIn(_ signInManager: any SignInManager) -> SessionGraph? {
    let graph = remember { mutableStateOf(signInManager.signedIn) }
    StartedEffect(0) {
        for await now in signInManager.observeSignedIn() {
            guard !Task.isCancelled else { return }
            graph.value = now
        }
    }
    return graph.value
}
