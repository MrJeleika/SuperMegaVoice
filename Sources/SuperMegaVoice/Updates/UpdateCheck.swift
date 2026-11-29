import AppKit

extension AppState {
    func checkForUpdates() {
        guard !isUpdating, status != .recording, status != .transcribing else { return }
        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        isUpdating = true
        Task {
            defer { isUpdating = false }
            do {
                let updater = XPCUpdater()
                let latest = try await updater.latestVersion()
                guard latest.compare(current, options: .numeric) == .orderedDescending else {
                    _ = updateAlert("You're up to date", "Super Mega Voice \(current) is the latest version.", [])
                    return
                }
                guard
                    updateAlert(
                        "Version \(latest) is available", "You have \(current).", ["Install and Relaunch", "Later"])
                else { return }
                try await updater.install()
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.createsNewApplicationInstance = true
                try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
                NSApp.terminate(nil)
            } catch {
                _ = updateAlert(error.localizedDescription, "You have version \(current).", [])
            }
        }
    }

    private func updateAlert(_ message: String, _ detail: String, _ buttons: [String]) -> Bool {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        for button in buttons { alert.addButton(withTitle: button) }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
