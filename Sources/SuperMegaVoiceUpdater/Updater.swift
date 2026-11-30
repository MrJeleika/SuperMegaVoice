import Foundation
import Security

// A Swift error loses its description when NSXPCConnection encodes it, an NSError that carries the text does not.
func failure(_ message: String) -> NSError {
    NSError(domain: "SuperMegaVoice", code: 0, userInfo: [NSLocalizedDescriptionKey: message])
}

final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        Updater.isAllowed(request.url) ? request : nil
    }
}

enum Updater {
    // The web URLs, not api.github.com: the API allows an anonymous address 60 requests an hour.
    static let releases = URL(string: "https://github.com/MrJeleika/SuperMegaVoice/releases")!
    static let maxDownloadSize = 200 << 20

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        return URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }()

    // GitHub serves release assets from a githubusercontent.com host that has changed over time.
    static func isAllowed(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host() else { return false }
        return host == "github.com" || host.hasSuffix(".githubusercontent.com")
    }

    static func version(fromTagURL url: URL?) -> String? {
        guard let parts = url?.pathComponents, parts.count > 2, parts[parts.count - 2] == "tag",
            let tag = parts.last, tag.hasPrefix("v"), tag.count > 1,
            tag.dropFirst().allSatisfy({ $0 == "." || ($0.isASCII && $0.isNumber) })
        else { return nil }
        return String(tag.dropFirst())
    }

    static func isNewer(_ version: String, than current: String) -> Bool {
        version.compare(current, options: .numeric) == .orderedDescending
    }

    static func latestVersion() async throws -> String {
        // releases/latest redirects to releases/tag/v<version>; a private repo or one without releases does not.
        var request = URLRequest(url: releases.appending(path: "latest"))
        request.httpMethod = "HEAD"
        let (_, response) = try await session.data(for: request)
        guard let version = version(fromTagURL: response.url) else { throw failure("No releases found.") }
        return version
    }

    static func requirement(of app: URL) throws -> SecRequirement {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
            SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess, let requirement
        else { throw failure("This copy of the app is not signed.") }
        return requirement
    }

    static func verify(_ app: URL, satisfies requirement: SecRequirement) throws {
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
            SecStaticCodeCheckValidityWithErrors(code, flags, requirement, nil) == errSecSuccess
        else { throw failure("The downloaded update is not signed with the same identity as this app.") }
    }

    static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    static func install(over host: URL) async throws {
        let fm = FileManager.default
        let current = Bundle(url: host)?.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let latest = try await latestVersion()
        guard isNewer(latest, than: current) else { throw failure("Version \(current) is already the latest.") }

        let requirement = try requirement(of: host)
        var text: CFString?
        // An ad-hoc signature is pinned to one exact build, so no other build could ever pass the check.
        guard SecRequirementCopyString(requirement, [], &text) == errSecSuccess,
            let text = text as String?, !text.hasPrefix("cdhash")
        else { throw failure("This build is ad-hoc signed and cannot verify updates. Install a signed build once.") }
        guard fm.isWritableFile(atPath: host.deletingLastPathComponent().path) else {
            throw failure("The app cannot be replaced where it is. Move it to the Applications folder first.")
        }

        // On the app's own volume, so the swap is a rename.
        let temp = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: host, create: true)
        // After a failed swap the only copy of the app may be in here.
        defer { if fm.fileExists(atPath: host.path) { try? fm.removeItem(at: temp) } }

        let (bytes, response) = try await session.bytes(
            from: releases.appending(path: "download/v\(latest)/SuperMegaVoice.zip"))
        guard (response as? HTTPURLResponse)?.statusCode == 200, isAllowed(response.url),
            response.expectedContentLength <= maxDownloadSize
        else { throw failure("Version \(latest) could not be downloaded.") }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            guard data.count <= maxDownloadSize else { throw failure("The download is too large.") }
        }
        let zip = temp.appending(path: "SuperMegaVoice.zip")
        try data.write(to: zip)

        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, temp.appending(path: "new").path]),
            let new = try fm.contentsOfDirectory(at: temp.appending(path: "new"), includingPropertiesForKeys: nil)
                .first(where: { $0.pathExtension == "app" }),
            try new.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
        else { throw failure("The download is not a valid archive.") }

        try verify(new, satisfies: requirement)
        // The signature does not cover modes or ACLs, so the archive could make the installed app writable by others.
        // Only after verify: chmod -N follows symlinks, and until then a symlink could point anywhere in the home folder.
        guard run("/bin/chmod", ["-R", "-N", new.path]), run("/bin/chmod", ["-R", "go-w,u-s,g-s", new.path]) else {
            throw failure("The downloaded update could not be prepared.")
        }
        // The version inside the verified bundle is the one that counts: the tag is not signed.
        guard let version = Bundle(url: new)?.infoDictionary?["CFBundleShortVersionString"] as? String,
            isNewer(version, than: current)
        else { throw failure("The downloaded version is not newer than \(current).") }

        // Moves the old bundle aside, the new one in, puts the old one back on failure and deletes it on success.
        _ = try fm.replaceItemAt(host, withItemAt: new)
    }
}
