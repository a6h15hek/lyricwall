import AppKit

@main
@MainActor
enum LyricWallMain {
    static func main() {
        let app = NSApplication.shared
        let controller = AppController()
        app.delegate = controller
        app.setActivationPolicy(.accessory)   // menu-bar only, no Dock icon
        withExtendedLifetime(controller) {
            app.run()
        }
    }
}
