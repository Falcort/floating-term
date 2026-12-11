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

  /// Seconds the camera morph takes: a black pill grows out of the camera cutout into the panel,
  /// and back into it on hide. 0 means no animation at all.
  static let animationDuration = 0.35

  /// Size in points of the small capsule that the camera morph starts from and ends in, centred
  /// on the middle of the camera cutout. macOS reports the whole reserved zone around the camera
  /// (59 x 40 points on a MacBook Pro) while the camera itself is a small hole in it, so a pill
  /// of the zone's size would show around the hole. Tune it by eye. It is kept inside the zone.
  static let cameraDotSize = CGSize(width: 12, height: 8)

  /// Fraction of the camera morph, counted from the camera, over which the shape fades in when
  /// the panel opens, and out, in reverse, when it closes, so that nothing stays visible near the
  /// camera whatever the exact size and place of its hole. 0.2 is the first fifth of the way out
  /// of the camera. 0 (or less) means no fade, and more than 1 is taken as 1.
  static let cameraFadePortion: CGFloat = 0.2

  /// Seconds of the slide and fade on a display with no camera cutout, and of the plain fade with
  /// Reduce Motion on. It is also how long the terminal text takes to fade in at the end of the
  /// morph. 0 means none of them.
  static let fallbackAnimationDuration = 0.15

  /// Seconds an animation may run past its duration before it is finished by hand. The animation
  /// is driven by the display link; if that never fires (a window on no screen, say), the real
  /// panel would stay invisible but key, taking the keyboard. This margin bounds that.
  static let animationWatchdogMargin = 0.5

  /// `true` morphs out of the camera cutout where the display has one. `false` always uses the
  /// fallback (slide and fade).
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
