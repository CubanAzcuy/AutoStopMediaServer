import JavaScriptKit
import SafeDI
import SdkApi

@Instantiable(fulfillingAdditionalTypes: [ServerAddressRules.self])
extension PageServerAddresses: @retroactive Instantiable {
    public static func instantiate() -> PageServerAddresses {
        PageServerAddresses(isHttpsPage: JSObject.global.location.object?.protocol.string == "https:")
    }
}
