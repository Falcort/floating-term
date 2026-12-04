import AppKit

/// The panel's background: a real `NSGlassEffectView` configured from `Config`.
/// Its content view is an empty placeholder; the terminal replaces it in a later step.
final class GlassContainer: NSGlassEffectView {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    cornerRadius = Config.cornerRadius
    style = Config.glassStyle
    tintColor = Config.glassTint
    contentView = NSView()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }
}
