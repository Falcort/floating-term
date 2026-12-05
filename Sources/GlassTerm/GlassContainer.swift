import AppKit

/// The panel's background: a real `NSGlassEffectView` configured from `Config`.
/// Its content view is an empty placeholder; the terminal replaces it in a later step.
final class GlassContainer: NSGlassEffectView {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    cornerRadius = Config.cornerRadiusOverride ?? Self.systemWindowCornerRadius()
    style = Config.glassStyle
    tintColor = Config.glassTint
    contentView = NSView()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  /// The corner radius of a standard titled window, so the panel matches system windows.
  /// Read once, when the container is created at launch. On macOS 27+ it comes from a window
  /// that is never shown; before that, or if the value can't be read, it is
  /// `Config.fallbackCornerRadius`.
  private static func systemWindowCornerRadius() -> CGFloat {
    if #available(macOS 27, *) {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
      if let contentView = window.contentView {
        // Without a layout pass the corners can come back inconsistent.
        contentView.layoutSubtreeIfNeeded()
        if let radius = contentView.effectiveCornerRadii?.topLeft, (1...64).contains(radius) {
          return radius
        }
      }
    }
    return Config.fallbackCornerRadius
  }
}
