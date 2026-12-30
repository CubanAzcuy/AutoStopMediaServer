import CoreStorageApi
import CoreStorageImpl
import SafeDI
import SdkApi
import SdkSession

@Instantiable(fulfillingAdditionalTypes: [SignOutCleanup.self])
extension ForgetsSignedOutServer: @retroactive Instantiable {
    public static func instantiate(serverStore: any ServerStore, storageDatabase: StorageDatabase) -> ForgetsSignedOutServer {
        ForgetsSignedOutServer(serverStore: serverStore) { await storageDatabase.forgetEverything() }
    }
}
