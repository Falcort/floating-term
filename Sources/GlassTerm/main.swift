import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    // LSUIElement in Info.plist keeps the bundled app out of the Dock from the first instant.
    // `swift run` and the bare binary have no Info.plist and start as `.prohibited`: no Dock
    // icon, but no windows and no activation either. `.accessory` allows both, still without a
    // Dock icon. Inside the bundle it is redundant but harmless.
    NSApp.setActivationPolicy(.accessory)
  }
}

let app = NSApplication.shared
// `NSApplication.delegate` is weak: this top-level constant is the strong reference.
let delegate = AppDelegate()
app.delegate = delegate
app.run()
