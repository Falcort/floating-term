import AppKit
import Testing

@testable import GlassTerm
@testable import SwiftTerm

/// The standard shortcuts on a host. No test uses the real clipboard: the view's
/// `selectionPasteboard`, which defaults to `NSPasteboard.general`, is replaced by a private,
/// uniquely named pasteboard, and released at the end. The tests that need a shell run a real
/// `/bin/sh` and kill it for real (see `TerminalHostTests`).
@MainActor
struct TerminalHostShortcutsTests {
  private func makeHost() -> TerminalHost {
    let host = TerminalHost(shellPath: "/bin/sh")
    host.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
    return host
  }

  /// A host whose copy and paste use a private pasteboard that holds `content`.
  private func makeHostWithPrivatePasteboard(
    holding content: String
  ) -> (host: TerminalHost, pasteboard: NSPasteboard) {
    let host = makeHost()
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("glassterm-test-\(UUID().uuidString)"))
    pasteboard.clearContents()
    pasteboard.setString(content, forType: .string)
    host.view.selectionPasteboard = pasteboard
    return (host, pasteboard)
  }

  private func killShell(of host: TerminalHost) {
    host.view.processDelegate = nil  // end the test's shell without a restart
    let pid = host.view.process.shellPid
    if pid > 1 { kill(pid, SIGKILL) }
  }

  private func wait(until condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(5)
    while !condition() && Date() < deadline {
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  /// Everything the terminal shows, scrollback included, as one text.
  private func screenText(of host: TerminalHost) -> String {
    host.selectAll()
    return host.view.getSelection() ?? ""
  }

  /// The `rows cols` lines that `stty size` printed, in order.
  private func reportedSizes(of host: TerminalHost) -> [[Int]] {
    screenText(of: host).split(separator: "\n").compactMap { line in
      let words = line.split(separator: " ")
      let numbers = words.compactMap { Int($0) }
      return words.count == 2 && numbers.count == 2 ? numbers : nil
    }
  }

  // MARK: Copy, paste, select all

  @Test func copyWithASelectionPutsExactlyTheSelectedTextOnThePasteboard() {
    let (host, pasteboard) = makeHostWithPrivatePasteboard(holding: "old")
    defer { pasteboard.releaseGlobally() }
    host.view.feed(text: "alpha")
    host.selectAll()
    #expect(host.view.selectionActive)
    let selected = host.view.getSelection() ?? ""
    #expect(selected.contains("alpha"))

    #expect(host.copySelection())
    #expect(pasteboard.string(forType: .string) == selected)
  }

  @Test func copyWithoutASelectionLeavesThePasteboardAlone() {
    let (host, pasteboard) = makeHostWithPrivatePasteboard(holding: "keep me")
    defer { pasteboard.releaseGlobally() }
    host.view.feed(text: "some text\r\n")
    #expect(!host.view.selectionActive)

    #expect(!host.copySelection())
    #expect(pasteboard.string(forType: .string) == "keep me")
  }

  @Test func pasteTypesThePasteboardTextAtThePrompt() async throws {
    let (host, pasteboard) = makeHostWithPrivatePasteboard(holding: "echo PASTED_$((6*7))")
    defer { pasteboard.releaseGlobally() }
    host.startShell()
    // Input typed before the shell sets up its line editing can be lost: wait for the prompt.
    try await wait { screenText(of: host).contains("$ ") }
    host.paste()
    // The paste reaches the shell a moment later; Enter must come after it.
    try await wait { screenText(of: host).contains("echo PASTED_$((6*7))") }
    host.view.send(txt: "\n")  // the paste has no newline: this runs it
    try await wait { screenText(of: host).contains("PASTED_42\n") }
    #expect(screenText(of: host).contains("PASTED_42\n"))
    killShell(of: host)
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

  @Test func theShellIsInTheForegroundAtItsPromptAndNotWhileAProgramRuns() async throws {
    let host = makeHost()
    host.startShell()
    try await wait { host.shellIsInForeground }
    #expect(host.shellIsInForeground)

    host.view.send(txt: "sleep 30\n")  // a program of its own process group
    try await wait { !host.shellIsInForeground }
    #expect(!host.shellIsInForeground)

    host.view.send([0x03])  // Ctrl+C ends the sleep: the shell is back at its prompt
    try await wait { host.shellIsInForeground }
    #expect(host.shellIsInForeground)
    killShell(of: host)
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

  @Test func theShellGetsTheNewRowsAndColumnsAfterAFontChange() async throws {
    let host = makeHost()
    host.startShell()
    host.view.send(txt: "stty size\n")
    try await wait { reportedSizes(of: host).count == 1 }
    let before = try #require(reportedSizes(of: host).first)

    #expect(host.changeFontSize(by: 6))
    host.view.send(txt: "stty size\n")
    try await wait { reportedSizes(of: host).count == 2 }
    let after = try #require(reportedSizes(of: host).last)

    // A bigger font leaves room for fewer rows and columns.
    #expect(after[0] < before[0])
    #expect(after[1] < before[1])
    killShell(of: host)
  }
}
