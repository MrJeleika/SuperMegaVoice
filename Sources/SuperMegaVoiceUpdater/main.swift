import Foundation
import Security

// Mirrored in the app's UpdateCheck.swift: the two processes share no code.
// No parameters, on purpose: a caller can start an update but cannot choose what gets installed or where.
@objc(UpdateService) protocol UpdateService {
    func check(reply: @escaping @Sendable (String?, Error?) -> Void)
    func install(reply: @escaping @Sendable (Error?) -> Void)
}

// This service sits in Contents/XPCServices of the app it updates.
let host = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

final class Service: NSObject, UpdateService, NSXPCListenerDelegate, Sendable {
    private let requirement: String

    init(requirement: String) {
        self.requirement = requirement
    }

    func check(reply: @escaping @Sendable (String?, Error?) -> Void) {
        Task {
            do {
                reply(try await Updater.latestVersion(), nil)
            } catch {
                reply(nil, failure(error.localizedDescription))
            }
        }
    }

    func install(reply: @escaping @Sendable (Error?) -> Void) {
        Task {
            do {
                try await Updater.install(over: host)
                reply(nil)
            } catch {
                reply(failure(error.localizedDescription))
            }
        }
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.setCodeSigningRequirement(requirement)
        connection.exportedInterface = NSXPCInterface(with: UpdateService.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }
}

// Fail closed: only the app itself may talk to the one process that has the network and can replace the app.
var text: CFString?
guard let code = try? Updater.requirement(of: host),
    SecRequirementCopyString(code, [], &text) == errSecSuccess, let requirement = text as String?
else { exit(1) }

let service = Service(requirement: requirement)
let listener = NSXPCListener.service()
listener.delegate = service
listener.resume()
