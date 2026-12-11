import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private var panel: TerminalPanel?
  private var hotKey: HotKey?
  private var screenObserver: NSObjectProtocol?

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
    var startupMessage = ""
    do {
      hotKey = try HotKey(keyCode: Config.hotKeyKeyCode, modifiers: Config.hotKeyModifiers) {
        [weak panel] in panel?.toggle()
      }
    } catch {
      shortcutFailed = true
      startupMessage +=
        "Cmd+` couldn't be registered (OSStatus \(error.status)).\r\n"
        + "Change Config.hotKeyKeyCode / hotKeyModifiers.\r\n"
    }

    // The login item, before the panel: only the installed app touches it. It may add one line to
    // the message that shows with the first panel: an error code, a register that returned no error
    // while the status says the item isn't there, or a request for the user's OK in System
    // Settings (not a failure).
    startupMessage +=
      LoginItem.apply(
        launchAtLogin: Config.launchAtLogin, service: MainAppLoginItem(),
        defaults: .standard, bundleIdentifier: Bundle.main.bundleIdentifier,
        bundleURL: Bundle.main.bundleURL, home: FileManager.default.homeDirectoryForCurrentUser)
      ?? ""
    panel.startupMessage = startupMessage.isEmpty ? nil : startupMessage

    // The panel follows the displays while it is open, and a launch show that found no screen is
    // done by the first change that brings one (below).
    screenObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { [weak panel] _ in
      MainActor.assumeIsolated { panel?.screensChanged() }
    }

    // With a screen, the panel gets its frame, still hidden, and the shell starts with the final
    // size. Without one, both wait for the first show that finds a screen. A failed registration
    // shows the panel at launch: never leave the user with a hidden panel that nothing can show.
    // With no screen at launch that show stays pending until a screen change brings one.
    panel.prepare(showing: shortcutFailed)
  }
}

let app = NSApplication.shared
// `NSApplication.delegate` is weak: this top-level constant is the strong reference.
let delegate = AppDelegate()
app.delegate = delegate
app.run()
