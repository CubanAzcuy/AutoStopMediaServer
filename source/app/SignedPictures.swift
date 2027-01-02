import SdkSession
import SwiftMultiplatformHttp
import TileCore
import TileUI

/// Loads pictures with the signed-in server's sign-in headers: their addresses carry no token (Plex
/// refuses a picture without one). `ServerAuth` gives the headers only for that server's address.
struct SignedPictureClient: NetworkClient {
    let network: any NetworkClient
    let serverAuth: ServerAuth

    func execute(_ request: NetworkRequest) async throws -> NetworkResponse {
        var signed = request
        for (name, value) in serverAuth.headersFor(url: request.url.absoluteString) {
            signed.headers[name] = value
        }
        return try await network.execute(signed)
    }
}

/// Makes every picture the app shows go through `SignedPictureClient`. Call it before the first
/// one. `http` is the app's client, which pictures share where the platform's folder says so; the
/// memory for decoded pictures is by the device there too.
func installSignedPictures(_ serverAuth: ServerAuth, http: any HttpClient) {
    SingletonImageLoader.setSafe {
        let builder = ImageLoaderBuilder()
            .addFetcher(
                HTTPFetcherFactory(
                    client: SignedPictureClient(
                        network: platformPictureNetwork(http),
                        serverAuth: serverAuth,
                    )
                )
            )
        if let bytes = platformPictureMemoryBytes() {
            builder.memoryCache(RealMemoryCache(maxSize: bytes))
        }
        return builder.platformDefaults().build()
    }
}
