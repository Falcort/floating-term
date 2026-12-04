import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    // LSUIElement in Info.plist already keeps the bundled app out of the Dock from the first
    // instant. This covers `swift run` and the bare binary, which have no Info.plist.
    // Inside the bundle it is redundant but harmless.
    NSApp.setActivationPolicy(.accessory)
  }
}

let app = NSApplication.shared
// `NSApplication.delegate` is weak: this top-level constant is the strong reference.
let delegate = AppDelegate()
app.delegate = delegate
app.run()
