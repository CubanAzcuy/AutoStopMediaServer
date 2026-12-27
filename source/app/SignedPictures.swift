import SdkSession
import TileCore
import TileUI

/// Loads pictures with the signed-in server's sign-in headers: their addresses carry no token (Plex refuses a picture without one).
/// `ServerAuth` gives the headers only for that server's address.
struct SignedPictureClient: NetworkClient {
    let network: any NetworkClient
    let serverAuth: ServerAuth

    func execute(_ request: NetworkRequest) async throws -> NetworkResponse {
        var signed = request
        for (name, value) in serverAuth.headersFor(url: request.url.absoluteString) { signed.headers[name] = value }
        return try await network.execute(signed)
    }
}

/// Makes every picture the app shows go through `SignedPictureClient`. Call it before the first one.
func installSignedPictures(_ serverAuth: ServerAuth) {
    SingletonImageLoader.setSafe {
        ImageLoaderBuilder()
            .addFetcher(HTTPFetcherFactory(client: SignedPictureClient(network: PlatformNetworkClient(), serverAuth: serverAuth)))
            .platformDefaults()
            .build()
    }
}
