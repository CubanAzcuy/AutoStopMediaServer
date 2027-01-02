import Android
import CoreUI
import Foundation
import SdkSession
import SwiftMultiplatform
import SwiftMultiplatformHttp
import SwiftMultiplatformRuntime
import TileCore
import TileUI

// Android's pictures: they go over the app's own HTTP client (one connection pool, the system's
// certificates), their memory is sized by the device, and it is given back when Android says it
// runs short, as Glide does in the Kotlin app.

/// The most decoded pictures are kept in, on a device with room.
private let mostPictureBytes = 64 * 1024 * 1024
/// The part of the app's memory for them.
private let pictureShare = 4

// ComponentCallbacks2's levels.
private let trimRunningCritical = 15
private let trimUiHidden = 20
private let trimBackground = 40

/// Registered once for the app's life.
private nonisolated(unsafe) var listensForTrim = false

/// A quarter of the app's memory (`ActivityManager.getMemoryClass`, 192 MB on a SHIELD), no more
/// than 64 MB.
func platformPictureMemoryBytes() -> Int? {
    var value = [CChar](repeating: 0, count: 92)  // PROP_VALUE_MAX
    let length = Int(__system_property_get("dalvik.vm.heapgrowthlimit", &value))
    let text = String(
        decoding: value.prefix(max(length, 0)).map { UInt8(bitPattern: $0) },
        as: UTF8.self,
    )
    guard let megabytes = Int(text.prefix { $0.isNumber }) else { return nil }
    return min(megabytes * 1024 * 1024 / pictureShare, mostPictureBytes)
}

func platformPictureNetwork(_ http: any HttpClient) -> any NetworkClient {
    AppHttpNetworkClient(http: http)
}

/// Tile's transport over the app's HTTP client.
private struct AppHttpNetworkClient: NetworkClient {
    let http: any HttpClient

    func execute(_ request: NetworkRequest) async throws -> NetworkResponse {
        var sent = HttpRequest(request.url.absoluteString, method: request.method)
        for (name, value) in request.headers { sent.headers.add(name, value) }
        // Some servers refuse a request without one.
        if sent.headers["User-Agent"] == nil { sent.headers["User-Agent"] = "Tile/1.0" }
        // The login doesn't go along where the server sends the picture's request elsewhere.
        let received = try await http.send(sent.keepingLoginAtHome())
        // Repeated names joined with ", ", as URLSession gives them.
        var headers: [String: String] = [:]
        for (name, value) in received.headers.fields {
            let key = name.lowercased()
            headers[key] = headers[key].map { $0 + ", " + value } ?? value
        }
        return NetworkResponse(
            statusCode: received.status,
            headers: headers,
            body: Data(received.body),
        )
    }
}

/// Trims the pictures when Android asks for memory back.
@Composable
func TrimsPicturesWhenShort() {
    let context = LocalContext.current
    LaunchedEffect(runOnce) { _ in
        guard !listensForTrim, let application = context.call("getApplicationContext").object,
            let listener = JavaObject.listener(
                "android.content.ComponentCallbacks2",
                { method, arguments in
                    if method == "onTrimMemory", let level = arguments.first?.int {
                        trimPictures(level: level)
                    }
                    return nil
                },
            )
        else { return }
        listensForTrim = true
        application.call("registerComponentCallbacks", .object(listener))
    }
}

/// Gone to the background: everything. Hidden, or about to be short while showing: half.
private func trimPictures(level: Int) {
    guard level >= trimUiHidden || level == trimRunningCritical,
        let cache = SingletonImageLoader.get().memoryCache
    else { return }
    cache.trimToSize(level >= trimBackground ? 0 : cache.maxSize / 2)
    clearDecodedPictures()
}
