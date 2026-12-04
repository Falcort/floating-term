import AppKit

/// Every setting of GlassTerm lives here. Edit a value, then rebuild with `scripts/build-app.sh`.
enum Config {
  /// Fraction of the screen's usable width (below the menu bar, above the Dock) the panel takes.
  static let panelWidthRatio: CGFloat = 0.30

  /// Gap in points between the panel and the screen edges, so the rounded corners show.
  static let panelMargin: CGFloat = 8

  /// Corner radius of the glass in points. Starting value, tuned by eye.
  static let cornerRadius: CGFloat = 18

  /// Glass style: `.regular` or `.clear`.
  static let glassStyle: NSGlassEffectView.Style = .regular

  /// Optional tint of the glass, alpha included. `nil` means no tint.
  static let glassTint: NSColor? = nil
}
