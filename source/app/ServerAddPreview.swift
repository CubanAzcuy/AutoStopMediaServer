import CoreNavigation
import CoreStorageImpl
import CoreUI
import FeatureServerAddApi
import FeatureServerAddImpl
import SafeDI
import SdkSession
import SwiftMultiplatform
import SwiftMultiplatformHttp
import SwiftMultiplatformRuntime

// Debug only, to look at the add-server screen before the app's root wires it: set `showsServerAddPreview`. Everything it saves is in
// memory. This file and its line in App.swift can be dropped.

let showsServerAddPreview = false

@Composable
func ServerAddPreview() {
    let presenters = remember { serverAddPreviewPresenters() }
    ServerAddRoute(key: ServerAdd(), navigator: RecordingNavigator(), presenters: presenters)
}

private func serverAddPreviewPresenters() -> Instantiator<ServerAddPresenter> {
    let database = try! StorageDatabase.inMemory()
    let http = PlatformHttp()
    let identity = AppIdentity(version: "preview", platform: "Android", deviceName: "Preview")
    let deviceIdentity = DeviceIdentity(deviceStore: SqlDeviceStore(storageDatabase: database), appIdentity: identity)
    let mediaApis = DefaultMediaApis(http: http, deviceIdentity: deviceIdentity, appIdentity: identity)
    let serverStore = SqlServerStore(storageDatabase: database)
    let signInManager = DefaultSignInManager(mediaApis: mediaApis, serverStore: serverStore,
                                             accountLockStore: SqlAccountLockStore(storageDatabase: database), serverAuth: ServerAuth())
    let completeSignIn = CompleteSignIn(serverStore: serverStore, signInManager: signInManager)
    return Instantiator { key in
        ServerAddPresenter(key: key, mediaApis: mediaApis, serverStore: serverStore, completeSignIn: completeSignIn)
    }
}
