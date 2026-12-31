import SafeDI
import SdkApi

@Instantiable(fulfillingAdditionalTypes: [ServerAddressRules.self])
extension EveryServerAddress: Instantiable {
    public static func instantiate() -> EveryServerAddress { EveryServerAddress() }
}
