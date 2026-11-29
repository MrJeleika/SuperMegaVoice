@preconcurrency import Bootstrap
import Foundation
import os

// Mirrored in the app's XPCTranscriber.swift: the two processes share no code.
@objc(TranscriptionService) protocol TranscriptionService {
    func load(_ bookmark: Data, v3: Bool, reply: @escaping @Sendable (Error?) -> Void)
    func transcribe(_ samples: Data, reply: @escaping @Sendable (String?, Error?) -> Void)
}

// A Swift error loses its description when NSXPCConnection encodes it, an NSError that carries the text does not.
func failure(_ message: String) -> NSError {
    NSError(domain: "SuperMegaVoice", code: 0, userInfo: [NSLocalizedDescriptionKey: message])
}

final class Service: NSObject, TranscriptionService, NSXPCListenerDelegate, Sendable {
    private let transcriber = OSAllocatedUnfairLock<ParakeetTranscriber?>(initialState: nil)

    func load(_ bookmark: Data, v3: Bool, reply: @escaping @Sendable (Error?) -> Void) {
        do {
            // Resolving the app's bookmark is what lets this sandbox read the model folder.
            var isStale = false
            let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale)
            let loaded = try ParakeetTranscriber(folder: folder, v3: v3)
            transcriber.withLock { $0 = loaded }
            reply(nil)
        } catch {
            reply(failure(error.localizedDescription))
        }
    }

    func transcribe(_ samples: Data, reply: @escaping @Sendable (String?, Error?) -> Void) {
        guard let transcriber = transcriber.withLock({ $0 }) else {
            return reply(nil, failure("The model is not loaded."))
        }
        let count = samples.count / MemoryLayout<Float>.size
        let floats = [Float](unsafeUninitializedCapacity: count) { buffer, initialized in
            _ = samples.copyBytes(to: buffer)
            initialized = count
        }
        Task {
            do {
                reply(try await transcriber.transcribe(floats), nil)
            } catch {
                reply(nil, failure(error.localizedDescription))
            }
        }
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: TranscriptionService.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }
}

// Fail closed: the sandbox rules in the entitlements must have cut this process off from the window server,
// which is what keeps third-party code here from tapping or posting keyboard events.
var port = mach_port_t()
guard bootstrap_look_up(bootstrap_port, "com.apple.windowserver.active", &port) != KERN_SUCCESS else { exit(1) }

let service = Service()
let listener = NSXPCListener.service()
listener.delegate = service
listener.resume()
