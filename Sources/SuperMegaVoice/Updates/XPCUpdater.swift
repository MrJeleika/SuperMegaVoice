import Foundation

// Mirrored in the updater's main.swift: the two processes share no code.
@objc(UpdateService) nonisolated protocol UpdateService {
    func check(reply: @escaping @Sendable (String?, Error?) -> Void)
    func install(reply: @escaping @Sendable (Error?) -> Void)
}

nonisolated final class XPCUpdater: Sendable {
    // NSXPCConnection is safe to use from any thread but is not marked Sendable.
    nonisolated(unsafe) private let connection = NSXPCConnection(serviceName: "local.supermegavoice.app.updater")

    init() {
        connection.remoteObjectInterface = NSXPCInterface(with: UpdateService.self)
        connection.resume()
    }

    deinit {
        connection.invalidate()
    }

    func latestVersion() async throws -> String {
        try await withCheckedThrowingContinuation { done in
            let proxy = connection.remoteObjectProxyWithErrorHandler { done.resume(throwing: $0) }
            guard let service = proxy as? UpdateService else {
                return done.resume(throwing: CocoaError(.xpcConnectionInvalid))
            }
            service.check { version, error in
                if let version {
                    done.resume(returning: version)
                } else {
                    done.resume(throwing: error ?? CocoaError(.xpcConnectionReplyInvalid))
                }
            }
        }
    }

    func install() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let proxy = connection.remoteObjectProxyWithErrorHandler { done.resume(throwing: $0) }
            guard let service = proxy as? UpdateService else {
                return done.resume(throwing: CocoaError(.xpcConnectionInvalid))
            }
            service.install { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }
}
