import AppKit
import ServiceManagement

/// "Open at login" via SMAppService (macOS 13+). Installs made by setup.sh / install.sh use a
/// LaunchAgent instead; then the login item is left alone so the app never starts twice.
enum LoginItem {
    static let agentLabel = "com.a6h15hek.lyricwall"

    static var managedByLaunchAgent: Bool {
        if ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == agentLabel { return true }
        let plist = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(agentLabel).plist")
        return FileManager.default.fileExists(atPath: plist.path)
    }

    static var isEnabled: Bool {
        managedByLaunchAgent || SMAppService.mainApp.status == .enabled
    }

    /// First launch of an install without a LaunchAgent (e.g. Homebrew): turn on Open at login once.
    static func configureOnFirstLaunch() {
        let key = "loginItemConfigured"
        guard !managedByLaunchAgent, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        try? SMAppService.mainApp.register()
    }

    static func setEnabled(_ on: Bool) {
        if managedByLaunchAgent {
            // The LaunchAgent decides; point the user at it instead of fighting it.
            let alert = NSAlert()
            alert.messageText = "LyricWall starts at login through a LaunchAgent"
            alert.informativeText = "It was installed with setup.sh or install.sh. To stop it starting at login, run:\nlaunchctl bootout gui/$(id -u)/\(agentLabel)"
            alert.runModal()
            return
        }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("LyricWall: login item change failed: \(error)")
        }
    }
}

enum SingleInstance {
    /// Quits if another copy of LyricWall is already running.
    static func ensure() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != me }
        if !others.isEmpty {
            NSLog("LyricWall: already running (pid \(others[0].processIdentifier)); quitting this copy")
            exit(0)
        }
    }
}
