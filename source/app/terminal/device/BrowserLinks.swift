import CoreHostApi
import FeatureDetailsApi

/// A title's links out of the app (a trailer hosted elsewhere), through the computer's browser.
struct BrowserLinks: ExternalLinks {
    let opener: any LinkOpener

    func open(_ url: String) -> Bool { opener.open(url) }
}
