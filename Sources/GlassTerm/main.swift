import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var panel: TerminalPanel?
  private var hotKey: HotKey?

  func applicationDidFinishLaunching(_ notification: Notification) {
    // LSUIElement in Info.plist keeps the bundled app out of the Dock from the first instant.
    // `swift run` and the bare binary have no Info.plist and start as `.prohibited`: no Dock
    // icon, but no windows and no activation either. `.accessory` allows both, still without a
    // Dock icon. Inside the bundle it is redundant but harmless.
    NSApp.setActivationPolicy(.accessory)

    let panel = TerminalPanel()
    self.panel = panel

    // The shortcut is installed whether or not there is a screen at launch.
    var shortcutFailed = false
    do {
      hotKey = try HotKey(keyCode: Config.hotKeyKeyCode, modifiers: Config.hotKeyModifiers) {
        [weak panel] in panel?.toggle()
      }
    } catch {
      shortcutFailed = true
      // The message shows with the first panel. Without a screen at launch, nothing can show it
      // before Step 6 handles screen changes: nothing more can be done until then.
      panel.startupMessage =
        "Cmd+` couldn't be registered (OSStatus \(error.status)).\r\n"
        + "Change Config.hotKeyKeyCode / hotKeyModifiers.\r\n"
    }

    // With a screen, the panel gets its frame, still hidden, and the shell starts with the final
    // size. Without one, both wait for the first show that finds a screen. A failed registration
    // shows the panel at launch: never leave the user with a hidden panel that nothing can show.
    panel.prepare(showing: shortcutFailed)
  }
}

let app = NSApplication.shared
// `NSApplication.delegate` is weak: this top-level constant is the strong reference.
let delegate = AppDelegate()
app.delegate = delegate
app.run()
