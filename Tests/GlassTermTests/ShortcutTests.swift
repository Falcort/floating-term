import AppKit
import Testing

@testable import GlassTerm

struct ShortcutTests {
  /// The mapping with a selection active, unless a test says otherwise.
  private func map(
    _ characters: String, _ modifiers: NSEvent.ModifierFlags, selection: Bool = true
  ) -> Shortcut? {
    Shortcut.from(characters: characters, modifiers: modifiers, selectionActive: selection)
  }

  @Test func commandAloneMapsTheStandardLetters() {
    #expect(map("c", .command) == .copy)
    #expect(map("v", .command) == .paste)
    #expect(map("a", .command) == .selectAll)
    #expect(map("k", .command) == .clear)
    #expect(map("q", .command) == .quit)
  }

  @Test func capsLockAndTheKeypadFlagsDoNotChangeTheShortcut() {
    #expect(map("C", [.command, .capsLock]) == .copy)
    #expect(map("+", [.command, .numericPad]) == .biggerFont)
    #expect(map("k", [.command, .function]) == .clear)
  }

  @Test func equalsAndPlusMakeTheFontBigger() {
    #expect(map("=", .command) == .biggerFont)
    #expect(map("+", .command) == .biggerFont)
    // `+` is Shift+`=` on a U.S. keyboard.
    #expect(map("=", [.command, .shift]) == .biggerFont)
    #expect(map("+", [.command, .shift]) == .biggerFont)
  }

  @Test func minusMakesTheFontSmaller() {
    #expect(map("-", .command) == .smallerFont)
  }

  @Test func anotherModifierPassesTheKeyOnToTheTerminal() {
    // Shift, Option and Control change the meaning of the key: the terminal keeps it.
    for letter in ["c", "v", "a", "k", "q", "-"] {
      #expect(map(letter, [.command, .shift]) == nil)
      #expect(map(letter, [.command, .option]) == nil)
      #expect(map(letter, [.command, .control]) == nil)
    }
    #expect(map("=", [.command, .option]) == nil)
    #expect(map("=", [.command, .control]) == nil)
  }

  @Test func withoutCommandNothingIsMapped() {
    // Control+C is the shell's interrupt, Option+E starts an accent, a bare letter is typing.
    for modifiers: NSEvent.ModifierFlags in [[], .control, .option, .shift, [.control, .option]] {
      for key in ["c", "v", "a", "k", "q", "-", "=", "+"] {
        #expect(map(key, modifiers) == nil)
      }
    }
  }

  @Test func copyNeedsASelection() {
    #expect(map("c", .command, selection: true) == .copy)
    // Without one, the panel still takes the key (it must not reach the terminal), and does
    // nothing: SwiftTerm's own copy would replace the clipboard with an empty text.
    #expect(map("c", .command, selection: false) == .nothing)
    #expect(map("C", [.command, .capsLock], selection: false) == .nothing)
  }

  @Test func theSelectionMattersOnlyToCopy() {
    for (key, shortcut) in [
      ("v", Shortcut.paste), ("a", .selectAll), ("k", .clear), ("q", .quit),
      ("=", .biggerFont), ("-", .smallerFont),
    ] {
      #expect(map(key, .command, selection: false) == shortcut)
      #expect(map(key, .command, selection: true) == shortcut)
    }
  }

  @Test func anotherModifierWithCopyPassesTheKeyOnWhateverTheSelection() {
    #expect(map("c", [.command, .shift], selection: false) == nil)
    #expect(map("c", .control, selection: true) == nil)  // the shell's interrupt
  }

  @Test func otherCommandKeysAreLeftAlone() {
    // Cmd+` is the global shortcut, handled before the panel sees it.
    for key in ["`", "z", "w", "0", "", "_"] {
      #expect(map(key, .command) == nil)
    }
  }

  @Test func theFontSizeMovesByTheStep() {
    #expect(Shortcut.fontSize(13, step: 1, min: 9, max: 28) == 14)
    #expect(Shortcut.fontSize(13, step: -1, min: 9, max: 28) == 12)
  }

  @Test func theFontSizeStaysWithinTheLimits() {
    #expect(Shortcut.fontSize(28, step: 1, min: 9, max: 28) == 28)
    #expect(Shortcut.fontSize(27.5, step: 1, min: 9, max: 28) == 28)
    #expect(Shortcut.fontSize(9, step: -1, min: 9, max: 28) == 9)
    #expect(Shortcut.fontSize(9.5, step: -1, min: 9, max: 28) == 9)
  }

  @Test func theConfiguredLimitsAreSane() {
    #expect(Config.fontSizeStep > 0)
    #expect(Config.minFontSize < Config.maxFontSize)
    #expect(Config.minFontSize...Config.maxFontSize ~= Config.fontSize)
  }
}
