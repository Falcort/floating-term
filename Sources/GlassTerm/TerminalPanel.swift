import AppKit

/// The borderless floating panel that holds the glass background.
final class TerminalPanel: NSPanel {
  init() {
    super.init(
      contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    level = .floating
    // NSPanel hides itself when the app is not active, and this app never is.
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    contentView = GlassContainer()
  }

  /// A borderless panel never becomes key (so never gets the keyboard) unless told so.
  override var canBecomeKey: Bool { true }

  /// Escape must reach the terminal (vim), never close the panel.
  override func cancelOperation(_ sender: Any?) {}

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

  /// Moves the panel to the screen under the mouse (else the main screen, else the first one).
  /// Returns `false`, and does nothing, when there is no screen at all.
  func positionOnScreenUnderMouse() -> Bool {
    let mouse = NSEvent.mouseLocation
    let screen =
      NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
    guard let screen else { return false }
    setFrame(Self.frame(in: screen.visibleFrame), display: true)
    return true
  }
}
