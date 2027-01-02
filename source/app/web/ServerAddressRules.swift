import JavaScriptKit
import SafeDI
import SdkApi
import SwiftMultiplatformHttp

@Instantiable(fulfillingAdditionalTypes: [ServerAddressRules.self])
extension PageServerAddresses: Instantiable {
    public static func instantiate() -> PageServerAddresses {
        var redirectCause = ""
        if case .network(let words) = HttpError.redirects { redirectCause = words }
        return PageServerAddresses(
            isHttpsPage: JSObject.global.location.object?.protocol.string == "https:",
            redirectCause: redirectCause,
        )
    }
}
