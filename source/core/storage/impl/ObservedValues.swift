import Foundation
import GRDB

extension StorageDatabase {
    /// What `read` gives now, and again after each change that makes it different. Only the newest
    /// is kept for a slow reader.
    func observedValues<Value: Equatable & Sendable>(
        _ read: @escaping @Sendable (Database) throws -> Value
    ) -> AsyncStream<Value> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Value.self,
            bufferingPolicy: .bufferingNewest(1),
        )
        let cancellable = ValueObservation.tracking(read).removeDuplicates()
            .start(
                in: writer,
                scheduling: .async(onQueue: DispatchQueue(label: "hourglass.storage.observation")),
                onError: { _ in continuation.finish() },
                onChange: { value in continuation.yield(value) },
            )
        continuation.onTermination = { _ in cancellable.cancel() }
        return stream
    }
}
