import AppKit

/// The floating panel that holds the glass background.
///
/// It is a titled window with all its chrome hidden, so that macOS itself makes the window
/// shape: the corners then match a native window, including the one next to a rounded display
/// corner. A borderless window has no such shape.
final class TerminalPanel: NSPanel {
  /// The terminal inside the glass, and the shell running in it.
  let terminalHost = TerminalHost()

  init() {
    // `.titled` and `.fullSizeContentView`: AppKit then creates no close, minimise or zoom
    // button, so there is nothing to hide. Adding `.closable`, `.miniaturizable` or `.resizable`
    // would create all three. `.nonactivatingPanel` lets the panel take the keyboard without
    // activating the app: the menu bar stays the previous app's, and hiding the panel leaves
    // that app where it was. It must be in the mask given to `init`: a mask changed afterwards
    // does not reach the window server's tags.
    super.init(
      contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
      backing: .buffered, defer: false)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    isMovable = false
    // Both lines are needed: together they remove the titled window's own full-size
    // `NSVisualEffectView` background, which would put a system blur under the glass.
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    // NSPanel hides itself when the app is not active, and this app never is.
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    let glass = GlassContainer()
    contentView = glass
    glass.host(terminalHost.view)
    // A shell that exited and was replaced hides the panel; the next show brings a fresh prompt.
    terminalHost.onShellRestarted = { [weak self] in self?.hide() }
    // A click inside the panel then gives the keyboard to the terminal.
    initialFirstResponder = terminalHost.view
    makeFirstResponder(terminalHost.view)
  }

  /// A borderless panel never becomes key (so never gets the keyboard) unless told so.
  override var canBecomeKey: Bool { true }

  /// Escape must reach the terminal (vim), never close the panel.
  override func cancelOperation(_ sender: Any?) {}

  /// The standard shortcuts. The app has no main menu, so nothing else maps Cmd+C to a copy:
  /// the panel handles the Command-only ones itself, and passes every other key on, so that the
  /// terminal keeps its own handling (Option stays a plain modifier, Control+C reaches the shell).
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.type == .keyDown,
      let shortcut = Shortcut.from(
        characters: event.charactersIgnoringModifiers ?? "", modifiers: event.modifierFlags,
        selectionActive: terminalHost.view.selectionActive)
    else { return super.performKeyEquivalent(with: event) }
    perform(shortcut)
    return true
  }

  /// Does what `shortcut` stands for. `quit` is a parameter so that a test never ends the process.
  func perform(_ shortcut: Shortcut, quit: () -> Void = { NSApp.terminate(nil) }) {
    switch shortcut {
    case .copy: terminalHost.copySelection()
    case .paste: terminalHost.paste()
    case .selectAll: terminalHost.selectAll()
    case .clear: terminalHost.clear()
    case .biggerFont: terminalHost.changeFontSize(by: Config.fontSizeStep)
    case .smallerFont: terminalHost.changeFontSize(by: -Config.fontSizeStep)
    case .quit: quit()  // Ends the shell too: quitting is not hiding.
    case .nothing: break
    }
  }

  /// The panel frame for a screen's `visibleFrame`: the left `widthRatio` of it, full height,
  /// inset by `margin` on every side. `nonisolated`: it is pure, so it must not inherit
  /// `NSPanel`'s main-actor isolation.
  nonisolated static func frame(
    in visibleFrame: NSRect,
    widthRatio: CGFloat = Config.panelWidthRatio,
    margin: CGFloat = Config.panelMargin
  ) -> NSRect {
    NSRect(
      x: visibleFrame.minX + margin,
      y: visibleFrame.minY + margin,
      width: visibleFrame.width * widthRatio - 2 * margin,
      height: visibleFrame.height - 2 * margin)
  }

  /// Whether `new` is really another frame than `old`. AppKit rounds a window's frame to whole
  /// device pixels (588.8 pt reads back as 589), so a difference under a point is no move.
  nonisolated static func needsMove(from old: NSRect, to new: NSRect) -> Bool {
    abs(old.minX - new.minX) > 1 || abs(old.minY - new.minY) > 1
      || abs(old.width - new.width) > 1 || abs(old.height - new.height) > 1
  }

  /// Gives the panel `newFrame`, if that is a move. macOS computes the corners that follow the
  /// display's rounded corners only at the `.normal` window level, so the level is lowered for
  /// the `setFrame` and put back after it. Set at `.floating` (also in `init`, with an empty
  /// frame), the bottom-left corner would be a plain 16 pt one.
  func move(to newFrame: NSRect) {
    guard Self.needsMove(from: frame, to: newFrame) else { return }
    level = .normal
    setFrame(newFrame, display: true)
    level = .floating
  }

  /// The screen under the mouse, else the main screen, else the first one. `nil` when there is
  /// no screen at all.
  private func screenUnderMouse() -> NSScreen? {
    let mouse = NSEvent.mouseLocation
    return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
      ?? NSScreen.screens.first
  }

  /// A step of bringing the panel up.
  enum Action: Equatable {
    case position, startShell, orderFront
  }

  /// What to do to bring the panel up. With no screen: nothing, so that the shortcut can be
  /// installed at launch anyway and the first show that finds a screen does the work. The shell
  /// is started once, after the frame is set, so that it sees the right rows and columns.
  nonisolated static func actions(hasScreen: Bool, shellStarted: Bool, showing: Bool) -> [Action] {
    guard hasScreen else { return [] }
    var actions: [Action] = [.position]
    if !shellStarted { actions.append(.startShell) }
    if showing { actions.append(.orderFront) }
    return actions
  }

  /// Text written in the terminal just before the shell starts, once: it then shows with the
  /// first panel, even when no screen was there at launch.
  var startupMessage: String?

  /// Brings the panel up on the screen under the mouse: positions it (hidden), starts the shell
  /// if it is not running yet, and shows the panel when `showing` is true. Showing makes the
  /// panel key with the terminal as first responder, so the user types right away, without
  /// activating the app. With no screen it does nothing and does not crash.
  func prepare(showing: Bool) {
    let screen = screenUnderMouse()
    for action in Self.actions(
      hasScreen: screen != nil, shellStarted: terminalHost.shellStarts > 0, showing: showing)
    {
      switch action {
      case .position:
        if let screen { move(to: Self.frame(in: screen.visibleFrame)) }
        layoutIfNeeded()
      case .startShell:
        if let message = startupMessage {
          terminalHost.view.feed(text: message)
          startupMessage = nil
        }
        terminalHost.startShell()
      case .orderFront:
        orderFrontRegardless()
        makeKey()
        makeFirstResponder(terminalHost.view)
      }
    }
  }

  func show() {
    prepare(showing: true)
  }

  /// Hides the panel. The shell keeps running: it is never terminated by hiding.
  func hide() {
    orderOut(nil)
  }

  func toggle() {
    if isVisible { hide() } else { show() }
  }
}
