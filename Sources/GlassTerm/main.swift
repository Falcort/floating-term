import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    // LSUIElement only applies inside the .app bundle. This also keeps `swift run`
    // and the bare `.build/release/GlassTerm` binary out of the Dock.
    NSApp.setActivationPolicy(.accessory)
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()  // top-level constant: keeps the delegate alive
app.delegate = delegate
app.run()
