import AppKit

/// The panel's background: a real `NSGlassEffectView` configured from `Config`.
/// Its content view is a plain container that hosts the terminal (see `host(_:)`).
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

  /// Puts `view` inside the glass, inset by `Config.terminalPadding` on every side, and keeps it
  /// that way when the glass resizes. Only the glass's content view is guaranteed to sit inside it.
  func host(_ view: NSView) {
    guard let container = contentView else { return }
    view.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(view)
    let padding = Config.terminalPadding
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: padding),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -padding),
      view.topAnchor.constraint(equalTo: container.topAnchor, constant: padding),
      view.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -padding),
    ])
  }

  /// On macOS 27 each corner follows the panel's container (the window shape), so the corner
  /// next to a rounded display corner is larger, like a native window at the same spot. A
  /// radius override forces a uniform radius. macOS 27.2 recomputes the corners when the panel
  /// moves only at the `.normal` window level, which is why `TerminalPanel.move(to:)` lowers
  /// the level around every `setFrame`.
  @available(macOS 27, *)
  override var cornerConfiguration: NSViewCornerConfiguration? {
    if let radius = Config.cornerRadiusOverride {
      return .corners(radius: .fixed(radius))
    }
    return .corners(radius: .containerConcentric(Config.fallbackCornerRadius))
  }
}
