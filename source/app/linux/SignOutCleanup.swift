import SafeDI
import SdkApi

@Instantiable(fulfillingAdditionalTypes: [SignOutCleanup.self])
extension KeepsSavedSignIns: Instantiable {
    public static func instantiate() -> KeepsSavedSignIns { KeepsSavedSignIns() }
}
