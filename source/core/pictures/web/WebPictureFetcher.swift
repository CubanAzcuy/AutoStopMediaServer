// swiftlint:disable force_unwrapping - browser built-ins: there, or the page cannot run
import CorePictures
import JavaScriptKit

/// The server would not give the picture, or the browser would not let the page have it.
public struct PictureUnavailable: Error {
    /// The answer's status; 0 when there was none to read.
    public var status: Int
}

/// `fetch`, so that the headers go with the request, and an object URL to show what came. The bytes
/// stay in the browser, and a picture drawn from an object URL can have its pixels read, which one
/// from another server's address can't.
public final class WebPictureFetcher: PictureFetcher {
    public init() {}

    @MainActor
    public func fetch(_ source: PictureSource) async throws -> FetchedPicture {
        let controller = JSObject.global.AbortController.function!.new()
        let options = JSObject.global.Object.function!.new()
        options.signal = controller.signal
        options.credentials = "omit"
        options.referrerPolicy = "no-referrer"
        let headers = JSObject.global.Headers.function!.new()
        for (name, value) in source.headers { _ = try? headers.throwing.append!(name, value) }
        options.headers = .object(headers)
        // A browser takes headers of the app's own along on a redirect, to whichever server it
        // names: one with headers is not followed.
        options.redirect = source.headers.isEmpty ? "follow" : "error"
        // One thread: the task's cancellation and this function are never at work at the same time.
        nonisolated(unsafe) let abort = controller
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let response = try await value(of: JSObject.global.fetch!(source.url, options).object!)
            guard let response = response.object, response.ok.boolean == true else {
                throw PictureUnavailable(status: Int(response.object?.status.number ?? 0))
            }
            let body = try await value(of: response.blob!().object!)
            try Task.checkCancellation()
            let blob = body.object!
            return FetchedPicture(
                address: JSObject.global.URL.object!.createObjectURL!(blob).string!,
                bytes: Int(blob.size.number!),
            )
        } onCancel: {
            _ = abort.abort!()
        }
    }

    @MainActor
    public func release(_ picture: FetchedPicture) {
        _ = JSObject.global.URL.object!.revokeObjectURL!(picture.address)
    }

    /// What the promise comes to. The reason it failed is not passed on: it may name the server.
    @MainActor
    private func value(of promise: JSObject) async throws -> JSValue {
        var closures: [JSClosure] = []
        defer { closures = [] }
        nonisolated(unsafe) var answer = JSValue.undefined
        let worked: Bool = await withCheckedContinuation { waiting in
            closures = [
                JSClosure { arguments in
                    answer = arguments.first ?? .undefined
                    waiting.resume(returning: true)
                    return .undefined
                },
                JSClosure { _ in
                    waiting.resume(returning: false)
                    return .undefined
                },
            ]
            _ = promise.then!(closures[0], closures[1])
        }
        try Task.checkCancellation()
        guard worked else { throw PictureUnavailable(status: 0) }
        return answer
    }
}

/// How much of the pictures' bytes is kept.
private let pictureCacheBytes = 32 * 1024 * 1024

/// Every picture of the app that needs a header, had once and kept up to a limit.
@MainActor public let pictureCache = PictureCache(
    fetcher: WebPictureFetcher(),
    limit: pictureCacheBytes,
)
