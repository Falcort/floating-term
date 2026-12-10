import AppKit
import Testing

@testable import GlassTerm
@testable import SwiftTerm

/// The standard shortcuts on a host that starts no shell. No test uses the real clipboard: the
/// view's `selectionPasteboard`, which defaults to `NSPasteboard.general`, is replaced by a private
/// pasteboard (see `makePrivatePasteboard`). The tests that need a real shell are in the
/// serialized `TerminalHostTests` suite (`TerminalHostShellShortcutsTests.swift`).
@MainActor
struct TerminalHostShortcutsTests {
  private func makeHost() -> TerminalHost {
    let host = TerminalHost(shellPath: "/bin/sh")
    host.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
    return host
  }

  private func wait(until condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(5)
    while !condition() && Date() < deadline {
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  // MARK: Copy, paste, select all

  @Test func copyWithASelectionPutsExactlyTheSelectedTextOnThePasteboard() {
    let host = makeHost()
    let pasteboard = makePrivatePasteboard(holding: "old")
    defer { pasteboard.releaseGlobally() }
    host.view.selectionPasteboard = pasteboard
    host.view.feed(text: "alpha")
    host.selectAll()
    #expect(host.view.selectionActive)
    let selected = host.view.getSelection() ?? ""
    #expect(selected.contains("alpha"))

    #expect(host.copySelection())
    #expect(pasteboard.string(forType: .string) == selected)
  }

  @Test func copyWithoutASelectionLeavesThePasteboardAlone() {
    let host = makeHost()
    let pasteboard = makePrivatePasteboard(holding: "keep me")
    defer { pasteboard.releaseGlobally() }
    host.view.selectionPasteboard = pasteboard
    host.view.feed(text: "some text\r\n")
    #expect(!host.view.selectionActive)

    #expect(!host.copySelection())
    #expect(pasteboard.string(forType: .string) == "keep me")
  }

  @Test func selectAllSelectsTheWholeTerminal() {
    let host = makeHost()
    host.view.feed(text: "alpha\r\nbeta\r\n")
    host.selectAll()
    #expect(host.view.selectionActive)
    let text = host.view.getSelection() ?? ""
    #expect(text.contains("alpha"))
    #expect(text.contains("beta"))
  }

  // MARK: Cmd+K

  @Test func theScrollbackAlwaysGoesAndCtrlLOnlyWhenTheShellIsInTheForeground() {
    #expect(
      TerminalHost.clearSteps(shellInForeground: true) == [.clearScrollback, .redrawPrompt])
    #expect(TerminalHost.clearSteps(shellInForeground: false) == [.clearScrollback])
  }

  @Test func clearErasesTheScrollbackAndLeavesTheScreenAlone() async throws {
    let host = makeHost()
    // Far more lines than the 600 x 300 view shows, so that most of them are in the scrollback.
    host.view.feed(text: (1...200).map { "marker \($0)\r\n" }.joined())
    try await wait { screenText(of: host).contains("marker 1\n") }
    #expect(screenText(of: host).contains("marker 1\n"))

    host.clear()  // no shell runs: the scrollback only
    try await wait { !screenText(of: host).contains("marker 1\n") }
    let text = screenText(of: host)
    #expect(!text.contains("marker 1\n"))
    #expect(text.contains("marker 200"))  // the visible screen is the shell's to clear
  }

  @Test func clearWithNoShellRunningIsHarmless() {
    let host = makeHost()
    #expect(host.shellStarts == 0)
    #expect(!host.shellIsInForeground)
    host.clear()
  }

  // MARK: Font size

  @Test func theFontSizeStepsAndTheViewFollows() {
    let host = makeHost()
    let start = host.view.font.pointSize
    #expect(start == Config.fontSize)
    #expect(host.changeFontSize(by: Config.fontSizeStep))
    #expect(host.view.font.pointSize == start + Config.fontSizeStep)
    #expect(host.changeFontSize(by: -Config.fontSizeStep))
    #expect(host.view.font.pointSize == start)
  }

  @Test func theFontKeepsItsFamilyWhenTheSizeChanges() {
    let host = makeHost()
    let name = host.view.font.fontName
    host.changeFontSize(by: 3)
    #expect(host.view.font.fontName == name)
  }

  @Test func theFontSizeStopsAtTheLimits() {
    let host = makeHost()
    #expect(host.changeFontSize(by: 1000))
    #expect(host.view.font.pointSize == Config.maxFontSize)
    #expect(!host.changeFontSize(by: Config.fontSizeStep))
    #expect(host.view.font.pointSize == Config.maxFontSize)

    #expect(host.changeFontSize(by: -1000))
    #expect(host.view.font.pointSize == Config.minFontSize)
    #expect(!host.changeFontSize(by: -Config.fontSizeStep))
    #expect(host.view.font.pointSize == Config.minFontSize)
  }
}
