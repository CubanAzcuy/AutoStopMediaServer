import SafeDI
import SdkApi

@Instantiable(fulfillingAdditionalTypes: [ServerAddressRules.self])
extension EveryServerAddress: @retroactive Instantiable {
    public static func instantiate() -> EveryServerAddress { EveryServerAddress() }
}
