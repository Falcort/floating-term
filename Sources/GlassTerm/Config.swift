import AppKit
import Carbon.HIToolbox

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

  /// PostScript name of the terminal font. If it is not installed, the system monospaced font
  /// is used instead.
  static let fontName = "JetBrainsMono-Regular"

  /// Size of the terminal font in points.
  static let fontSize: CGFloat = 13

  /// Points that Cmd+Plus and Cmd+Minus add to or take off the terminal font size. The size is
  /// not saved: each launch starts again at `fontSize`.
  static let fontSizeStep: CGFloat = 1

  /// Smallest terminal font size in points that Cmd+Minus reaches.
  static let minFontSize: CGFloat = 9

  /// Largest terminal font size in points that Cmd+Plus reaches.
  static let maxFontSize: CGFloat = 28

  /// Seconds the camera morph takes: a glass shape grows out of the camera cutout, from no size at
  /// its centre, into the panel, and shrinks back into it on hide. It is Liquid Glass all the way
  /// (never black, and never below full opacity, since an opacity below 1 switches the glass
  /// off), so it appears and disappears by its size. 0 means no animation at all.
  static let animationDuration = 0.35

  /// Seconds the glass takes to slide in from the left edge on a display with no camera cutout. It
  /// is also how long the terminal text takes to fade in once the glass is there: when the morph or
  /// the slide ends, and at once with Reduce Motion on, which has no motion at all (the glass appears
  /// and disappears at once, and only the text fades in). The glass itself never fades: an opacity
  /// below 1 switches Liquid Glass off. 0 means none of them.
  static let fallbackAnimationDuration = 0.15

  /// Seconds an animation may run past its duration before it is finished by hand. The animation
  /// is driven by the display link; if that never fires (a window on no screen, say), the real
  /// panel would stay invisible but key, taking the keyboard. This margin bounds that.
  static let animationWatchdogMargin = 0.5

  /// `true` morphs out of the camera cutout where the display has one. `false` always uses the
  /// fallback (the slide).
  static let cameraAnimationEnabled = true

  /// `true` hides the panel when it stops being the window that takes the keyboard: clicking
  /// another app's window, or Cmd+Tab to another app, puts it back into the camera. The trade-off:
  /// with it on, clicking another app to drag a file from Finder, say, also hides the panel. `false`
  /// keeps the panel up until Cmd+` is pressed again. Nothing inside the panel hides it: clicks,
  /// selection, Escape and the shortcuts all leave it up.
  static let hidesOnFocusLoss = true

  /// `true` adds GlassTerm to the login items at its first launch, once. After that the user's
  /// choice in System Settings > General > Login Items & Extensions wins: removing the item there
  /// is never undone. `false` removes the item at the next launch if it is there. Only the
  /// installed app (the bundle `local.glassterm`) ever touches the login items.
  static let launchAtLogin = true

  /// Inner margin in points between the glass edge and the terminal text.
  static let terminalPadding: CGFloat = 10

  /// Path of the shell to start. `nil` means `$SHELL`, falling back to `/bin/zsh`.
  static let shellPath: String? = nil

  /// `false` keeps cells that set their own background colour (htop's bars, `git diff`
  /// highlights, a vim colour scheme) fully opaque, as Terminal.app does. `true` makes them as
  /// translucent as the default background, as iTerm2 does.
  static let translucentCellBackgrounds = false

  /// Key code of the global shortcut that shows and hides the panel. `kVK_ANSI_Grave` is 0x32,
  /// the key left of 1 on a U.S. keyboard. Change it for another keyboard layout.
  static let hotKeyKeyCode = UInt32(kVK_ANSI_Grave)

  /// Modifiers of the global shortcut, as Carbon flags: `cmdKey`, `optionKey`, `controlKey`,
  /// `shiftKey`. They import as `Int`, so combine them inside the conversion, for example
  /// `UInt32(cmdKey | optionKey)`.
  static let hotKeyModifiers = UInt32(cmdKey)

  /// Value of `LANG` for the shell, used only when `LANG` is missing and the system locale
  /// has no region to build one from.
  static let fallbackLang = "en_US.UTF-8"
}
