import AppKit
import Testing

@testable import GlassTerm
@testable import SwiftTerm

/// The panel is created but never shown: nothing appears on screen, and no event is posted. Key
/// events are built and handed straight to `performKeyEquivalent(with:)`. Cmd+Q and Cmd+V are
/// not run that way: one would end the test process, the other would read the real clipboard.
@MainActor
struct TerminalPanelShortcutsTests {
  private func makePanel() -> TerminalPanel {
    _ = NSApplication.shared  // a test process has no NSApp until something asks for it
    return TerminalPanel()
  }

  private func keyDown(_ characters: String, _ modifiers: NSEvent.ModifierFlags) -> NSEvent {
    NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
      context: nil, characters: characters, charactersIgnoringModifiers: characters,
      isARepeat: false, keyCode: 0)!
  }

  @Test func theMaskIsTheThreeBitsAndNoButton() {
    let panel = makePanel()
    #expect(panel.styleMask.contains(.titled))
    #expect(panel.styleMask.contains(.fullSizeContentView))
    #expect(panel.styleMask.contains(.nonactivatingPanel))
    #expect(!panel.styleMask.contains(.closable))
    #expect(!panel.styleMask.contains(.miniaturizable))
    #expect(!panel.styleMask.contains(.resizable))
  }

  @Test func thePanelCanTakeTheKeyboardAndStartsWithTheTerminalAsFirstResponder() {
    let panel = makePanel()
    #expect(panel.canBecomeKey)
    #expect(panel.firstResponder === panel.terminalHost.view)
  }

  @Test func quitCallsTheQuitAction() {
    let panel = makePanel()
    var quits = 0
    panel.perform(.quit) { quits += 1 }
    #expect(quits == 1)
  }

  @Test func theFontShortcutsReachTheTerminal() {
    let panel = makePanel()
    let view = panel.terminalHost.view
    let start = view.font.pointSize

    #expect(panel.performKeyEquivalent(with: keyDown("=", .command)))
    #expect(view.font.pointSize == start + Config.fontSizeStep)
    #expect(panel.performKeyEquivalent(with: keyDown("+", [.command, .shift])))
    #expect(view.font.pointSize == start + 2 * Config.fontSizeStep)
    #expect(panel.performKeyEquivalent(with: keyDown("-", .command)))
    #expect(panel.performKeyEquivalent(with: keyDown("-", .command)))
    #expect(view.font.pointSize == start)
  }

  @Test func selectAllAndClearReachTheTerminal() {
    let panel = makePanel()
    let view = panel.terminalHost.view
    view.feed(text: "hello\r\n")
    #expect(panel.performKeyEquivalent(with: keyDown("a", .command)))
    #expect(view.selectionActive)
    #expect(panel.performKeyEquivalent(with: keyDown("k", .command)))
  }

  /// A panel whose terminal copies to a private pasteboard that holds `content`: no test uses the
  /// real clipboard.
  private func makePanelWithPrivatePasteboard(
    holding content: String
  ) -> (panel: TerminalPanel, pasteboard: NSPasteboard) {
    let panel = makePanel()
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("glassterm-test-\(UUID().uuidString)"))
    pasteboard.clearContents()
    pasteboard.setString(content, forType: .string)
    panel.terminalHost.view.selectionPasteboard = pasteboard
    return (panel, pasteboard)
  }

  @Test func copyWithoutASelectionIsHandledAndLeavesThePasteboardAlone() {
    let (panel, pasteboard) = makePanelWithPrivatePasteboard(holding: "keep me")
    defer { pasteboard.releaseGlobally() }
    #expect(!panel.terminalHost.view.selectionActive)

    // Handled (true): the key must not reach the terminal. The pasteboard is untouched.
    #expect(panel.performKeyEquivalent(with: keyDown("c", .command)))
    #expect(pasteboard.string(forType: .string) == "keep me")
  }

  @Test func copyWithASelectionPutsTheSelectedTextOnThePasteboard() {
    let (panel, pasteboard) = makePanelWithPrivatePasteboard(holding: "old")
    defer { pasteboard.releaseGlobally() }
    let view = panel.terminalHost.view
    view.feed(text: "hello")
    #expect(panel.performKeyEquivalent(with: keyDown("a", .command)))
    #expect(view.selectionActive)

    #expect(panel.performKeyEquivalent(with: keyDown("c", .command)))
    let copied = pasteboard.string(forType: .string) ?? ""
    #expect(copied == view.getSelection())
    #expect(copied.contains("hello"))
  }

  @Test func ctrlCIsNotACopyAndReachesTheShell() {
    let (panel, pasteboard) = makePanelWithPrivatePasteboard(holding: "keep me")
    defer { pasteboard.releaseGlobally() }
    #expect(!panel.performKeyEquivalent(with: keyDown("c", .control)))
    #expect(pasteboard.string(forType: .string) == "keep me")
  }

  @Test func aKeyThatIsNotAShortcutIsNotHandledByThePanel() {
    let panel = makePanel()
    let view = panel.terminalHost.view
    let start = view.font.pointSize
    // Option+= is not a shortcut: it goes on to the terminal, and the font does not change.
    #expect(!panel.performKeyEquivalent(with: keyDown("=", .option)))
    #expect(!panel.performKeyEquivalent(with: keyDown("-", [.command, .option])))
    #expect(view.font.pointSize == start)
  }
}
