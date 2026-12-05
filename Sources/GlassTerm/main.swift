import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var panel: TerminalPanel?

  func applicationDidFinishLaunching(_ notification: Notification) {
    // LSUIElement in Info.plist keeps the bundled app out of the Dock from the first instant.
    // `swift run` and the bare binary have no Info.plist and start as `.prohibited`: no Dock
    // icon, but no windows and no activation either. `.accessory` allows both, still without a
    // Dock icon. Inside the bundle it is redundant but harmless.
    NSApp.setActivationPolicy(.accessory)

    let panel = TerminalPanel()
    self.panel = panel
    if panel.positionOnScreenUnderMouse() {
      // Not key and the app is not activated: focus and activation come in a later step.
      panel.orderFrontRegardless()
      // The shell starts once the terminal has its final size, so it sees the right rows and columns.
      panel.layoutIfNeeded()
      panel.terminalHost.startShell()
    }
  }
}

let app = NSApplication.shared
// `NSApplication.delegate` is weak: this top-level constant is the strong reference.
let delegate = AppDelegate()
app.delegate = delegate
app.run()
