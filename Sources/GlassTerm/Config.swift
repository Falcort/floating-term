import AppKit

/// Every setting of GlassTerm lives here. Edit a value, then rebuild with `scripts/build-app.sh`.
enum Config {
  /// Fraction of the screen's usable width (below the menu bar, above the Dock) the panel takes.
  static let panelWidthRatio: CGFloat = 0.40

  /// Gap in points between the panel and the screen edges, so the rounded corners show.
  static let panelMargin: CGFloat = 8

  /// Corner radius of the panel in points. `nil` lets the system shape the corners (macOS 27+:
  /// like a native window at the same spot, so concentric with the display's rounded corners);
  /// a number forces that uniform radius on all four corners.
  static let cornerRadiusOverride: CGFloat? = nil

  /// Uniform radius before macOS 27, and the minimum of the concentric radius on macOS 27.
  /// macOS 27.2 gives a standard window 16 points away from the display corners.
  static let fallbackCornerRadius: CGFloat = 16

  /// Glass style: `.regular` or `.clear`.
  static let glassStyle: NSGlassEffectView.Style = .regular

  /// Optional tint of the glass, alpha included. `nil` means no tint.
  static let glassTint: NSColor? = nil
}
