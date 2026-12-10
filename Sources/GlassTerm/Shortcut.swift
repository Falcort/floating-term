import AppKit

/// What a Command key press does in the panel. An `LSUIElement` app has no main menu, so the
/// panel maps these itself (see `TerminalPanel.performKeyEquivalent(with:)`).
enum Shortcut: Equatable {
  case copy, paste, selectAll, clear, biggerFont, smallerFont, quit

  /// A shortcut with nothing to act on (Cmd+C without a selection): the panel still takes the
  /// key, so that it never reaches the terminal, and does nothing.
  case nothing

  /// The shortcut a key press stands for, or `nil` when the terminal keeps the key.
  ///
  /// Only Command, alone: Shift, Option and Control change the meaning (Option is not Meta, and
  /// Control+C belongs to the shell), so any of them passes the key on. The one exception is
  /// Shift with `=` or `+`, since `+` is Shift+`=` on a U.S. keyboard. `characters` are the
  /// event's `charactersIgnoringModifiers`; Caps Lock, the numeric keypad and the function key
  /// flags are ignored. Copy needs a selection: SwiftTerm's own `copy` would empty the clipboard
  /// without one.
  static func from(
    characters: String, modifiers: NSEvent.ModifierFlags, selectionActive: Bool
  ) -> Shortcut? {
    let held = modifiers.intersection([.command, .shift, .option, .control])
    switch (characters.lowercased(), held) {
    case ("c", [.command]): return selectionActive ? .copy : .nothing
    case ("v", [.command]): return .paste
    case ("a", [.command]): return .selectAll
    case ("k", [.command]): return .clear
    case ("q", [.command]): return .quit
    case ("-", [.command]): return .smallerFont
    case ("=", [.command]), ("=", [.command, .shift]),
      ("+", [.command]), ("+", [.command, .shift]):
      return .biggerFont
    default: return nil
    }
  }

  /// `current` moved by `step` points and kept within `min`...`max`.
  static func fontSize(
    _ current: CGFloat, step: CGFloat, min minimum: CGFloat, max maximum: CGFloat
  ) -> CGFloat {
    min(max(current + step, minimum), maximum)
  }
}
