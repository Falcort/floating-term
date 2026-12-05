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
    // The panel gets its frame, still hidden, so that the shell starts with the final size and
    // sees the right rows and columns.
    guard panel.positionOnScreenUnderMouse() else { return }
    panel.layoutIfNeeded()

    do {
      hotKey = try HotKey(keyCode: Config.hotKeyKeyCode, modifiers: Config.hotKeyModifiers) {
        [weak panel] in panel?.toggle()
      }
    } catch {
      // Never leave the user with a hidden panel that nothing can show.
      panel.show()
      panel.terminalHost.view.feed(
        text: "Cmd+` couldn't be registered (OSStatus \(error.status)).\r\n"
          + "Change Config.hotKeyKeyCode / hotKeyModifiers.\r\n")
    }
    panel.terminalHost.startShell()
  }
}

let app = NSApplication.shared
// `NSApplication.delegate` is weak: this top-level constant is the strong reference.
let delegate = AppDelegate()
app.delegate = delegate
app.run()
