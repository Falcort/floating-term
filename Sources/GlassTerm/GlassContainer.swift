import AppKit

/// The panel's background: a real `NSGlassEffectView` configured from `Config`.
/// Its content view is an empty placeholder; the terminal replaces it in a later step.
final class GlassContainer: NSGlassEffectView {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    // Computed once: the container is created once, at launch.
    cornerRadius = Self.resolvedCornerRadius(
      override: Config.cornerRadiusOverride,
      system: Self.systemWindowCornerRadius(),
      fallback: Config.fallbackCornerRadius)
    style = Config.glassStyle
    tintColor = Config.glassTint
    contentView = NSView()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  /// Picks the corner radius: the override if there is one, else the system value when it is
  /// plausible (within 1...64), else the fallback.
  nonisolated static func resolvedCornerRadius(
    override: CGFloat?, system: CGFloat?, fallback: CGFloat
  ) -> CGFloat {
    if let override { return override }
    if let system, (1...64).contains(system) { return system }
    return fallback
  }

  /// The corner radius of a standard macOS window, read from a window that is never shown.
  /// `nil` before macOS 27 or when it can't be read, never the fallback.
  ///
  /// `.fullSizeContentView` is required: in a plain `.titled` window the titlebar sits above
  /// the content view, which then reports 0 and would silently drop to the fallback.
  /// Only `topLeft` is read: the top corners are 16 wherever the window is, while the bottom
  /// ones follow the display's own rounded corners and depend on the window's position.
  static func systemWindowCornerRadius() -> CGFloat? {
    guard #available(macOS 27, *) else { return nil }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    return window.contentView?.effectiveCornerRadii?.topLeft
  }
}
