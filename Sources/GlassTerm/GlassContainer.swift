import AppKit

/// The panel's background: a real `NSGlassEffectView` configured from `Config`.
/// Its content view is an empty placeholder; the terminal replaces it in a later step.
final class GlassContainer: NSGlassEffectView {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    style = Config.glassStyle
    tintColor = Config.glassTint
    contentView = NSView()
    // Before macOS 27 there is no per-corner shape: one uniform radius.
    if #unavailable(macOS 27) {
      cornerRadius = Config.cornerRadiusOverride ?? Config.fallbackCornerRadius
    }
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  /// On macOS 27 each corner follows the panel's container (the window shape), so the corner
  /// next to a rounded display corner is larger, like a native window at the same spot. The
  /// system recomputes it whenever the panel moves. A radius override forces a uniform radius.
  @available(macOS 27, *)
  override var cornerConfiguration: NSViewCornerConfiguration? {
    if let radius = Config.cornerRadiusOverride {
      return .corners(radius: .fixed(radius))
    }
    return .corners(radius: .containerConcentric(Config.fallbackCornerRadius))
  }
}
