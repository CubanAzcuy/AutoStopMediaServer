import SafeDI
import SdkApi

@Instantiable(fulfillingAdditionalTypes: [SignOutCleanup.self])
extension KeepsSavedSignIns: @retroactive Instantiable {
    public static func instantiate() -> KeepsSavedSignIns { KeepsSavedSignIns() }
}
