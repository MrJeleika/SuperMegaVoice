import Foundation
import os

// Mirrored in the service's main.swift: the two processes share no code.
@objc(TranscriptionService) nonisolated protocol TranscriptionService {
    func load(_ bookmark: Data, v3: Bool, reply: @escaping @Sendable (Error?) -> Void)
    func transcribe(_ samples: Data, reply: @escaping @Sendable (String?, Error?) -> Void)
}

nonisolated final class XPCTranscriber: Transcriber {
    // NSXPCConnection is safe to use from any thread but is not marked Sendable.
    nonisolated(unsafe) private let connection = NSXPCConnection(serviceName: "local.supermegavoice.app.transcriber")
    private let bookmark: Data
    private let v3: Bool
    private let needsLoad = OSAllocatedUnfairLock(initialState: false)

    init(model: Model) async throws {
        // A plain bookmark carries read access to the folder into the service's sandbox; a path alone would not.
        bookmark = try model.url.bookmarkData()
        v3 = model.kind == .parakeetV3
        connection.remoteObjectInterface = NSXPCInterface(with: TranscriptionService.self)
        // launchd restarts a crashed service on the next message, with no model in it.
        connection.interruptionHandler = { [needsLoad] in needsLoad.withLock { $0 = true } }
        connection.resume()
        try await load()
    }

    deinit {
        connection.invalidate()
    }

    private func load() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let proxy = connection.remoteObjectProxyWithErrorHandler { done.resume(throwing: $0) }
            guard let service = proxy as? TranscriptionService else {
                return done.resume(throwing: CocoaError(.xpcConnectionInvalid))
            }
            service.load(bookmark, v3: v3) { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
        needsLoad.withLock { $0 = false }
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        if needsLoad.withLock({ $0 }) { try await load() }
        return try await withCheckedThrowingContinuation { done in
            let proxy = connection.remoteObjectProxyWithErrorHandler { done.resume(throwing: $0) }
            guard let service = proxy as? TranscriptionService else {
                return done.resume(throwing: CocoaError(.xpcConnectionInvalid))
            }
            service.transcribe(samples.withUnsafeBufferPointer { Data(buffer: $0) }) { text, error in
                if let text {
                    done.resume(returning: text)
                } else {
                    done.resume(throwing: error ?? CocoaError(.xpcConnectionReplyInvalid))
                }
            }
        }
    }
}
