import AppKit
import SwiftTerm

/// A `LocalProcessTerminalView` whose text colours follow the light or dark appearance,
/// on a fully transparent background so that the glass shows behind the text.
final class GlassTerminalView: LocalProcessTerminalView {
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyColors()
  }

  /// Foreground and caret: light in dark mode, dark in light mode. The dynamic system colour is
  /// resolved against this view's appearance, because SwiftTerm needs fixed RGB values.
  /// The default background stays transparent. The ANSI palette is left at SwiftTerm's default.
  func applyColors() {
    var text = NSColor.white
    effectiveAppearance.performAsCurrentDrawingAppearance {
      text = NSColor(cgColor: NSColor.labelColor.cgColor) ?? .white
    }
    nativeForegroundColor = text
    caretColor = text
    nativeBackgroundColor = .clear
  }
}

/// Owns the terminal view and the shell running in it, and starts a new shell when it exits.
@MainActor
final class TerminalHost: NSObject, LocalProcessTerminalViewDelegate {
  let view: GlassTerminalView

  /// The view holds its delegates weakly: this host (its `processDelegate`) and the clipboard
  /// guard are kept alive by whoever owns the host, and the guard by this property.
  let clipboardGuard: ClipboardReadGuard

  /// The shell to start; `Config.shellPath` unless a test passes another one.
  private let shellPath: String?

  /// How many shells this host has started, the first one and every restart.
  private(set) var shellStarts = 0

  /// Called after a shell exited and a new one was started. Not called when the restart guard
  /// gives up, so that the owner keeps the message visible.
  var onShellRestarted: (@MainActor () -> Void)?

  /// A shell that exits sooner than this after it started counts as a failed start.
  private static let quickExitDelay: TimeInterval = 2

  private var shellStartedAt = ProcessInfo.processInfo.systemUptime
  private var quickExits = 0

  init(shellPath: String? = Config.shellPath) {
    self.shellPath = shellPath
    let terminalView = GlassTerminalView(frame: .zero)
    view = terminalView
    clipboardGuard = ClipboardReadGuard(view: terminalView)
    super.init()
    view.processDelegate = self
    // The view sets `terminalDelegate` to itself in its init. The guard replaces it, after that,
    // only to deny OSC 52 clipboard reads; it forwards every other requirement to the view.
    view.terminalDelegate = clipboardGuard
    view.translucentCellBackgrounds = Config.translucentCellBackgrounds
    // Option must type characters on non-US layouts, so it is not Meta.
    view.optionAsMetaKey = false
    view.font =
      NSFont(name: Config.fontName, size: Config.fontSize)
      ?? .monospacedSystemFont(ofSize: Config.fontSize, weight: .regular)
    view.applyColors()
  }

  /// Starts the user's shell as a login shell in their home directory.
  func startShell() {
    shellStartedAt = ProcessInfo.processInfo.systemUptime
    shellStarts += 1
    let environment = ProcessInfo.processInfo.environment
    let shell = ShellLaunch.resolveShellPath(configured: shellPath, environment: environment)
    view.startProcess(
      executable: shell,
      args: [],
      environment: ShellLaunch.childEnvironment(from: environment, locale: .current),
      execName: ShellLaunch.loginExecName(forShell: shell),
      currentDirectory: NSHomeDirectory())
  }

  // MARK: LocalProcessTerminalViewDelegate

  /// When the shell exits, a new one replaces it in the same view. Unless it keeps exiting right
  /// after it starts: that would burn the CPU in a loop, so the second quick exit in a row stops it.
  func processTerminated(source: TerminalView, exitCode: Int32?) {
    let lifetime = ProcessInfo.processInfo.systemUptime - shellStartedAt
    quickExits = lifetime < Self.quickExitDelay ? quickExits + 1 : 0
    if quickExits >= 2 {
      view.feed(
        text: "\r\n[GlassTerm] The shell keeps exiting right after it starts. "
          + "Check Config.shellPath.\r\n")
      return
    }
    view.feed(text: "\u{1B}c")  // full reset, so the old screen does not linger
    view.applyColors()
    startShell()
    onShellRestarted?()
  }

  /// SwiftTerm already writes the error in the terminal; no restart.
  func processFailedToStart(source: TerminalView, error: LocalProcessError) {}

  func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

  func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

  func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
}
