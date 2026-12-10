import AppKit
import Testing

@testable import GlassTerm
@testable import SwiftTerm

/// The shortcut tests that run a real `/bin/sh`. They belong to `TerminalHostTests`, which is
/// serialized: forking several shells at once slows the main actor, and the restart guard of that
/// suite counts a shell that lives under two seconds as a failed start. The clipboard is a private
/// pasteboard, never the real one.
extension TerminalHostTests {
  /// Ends the test's shell without a restart.
  private func endShell(of host: TerminalHost) {
    host.view.processDelegate = nil
    killShell(of: host)
  }

  /// The `rows cols` lines that `stty size` printed, in order.
  private func reportedSizes(of host: TerminalHost) -> [[Int]] {
    screenText(of: host).split(separator: "\n").compactMap { line in
      let words = line.split(separator: " ")
      let numbers = words.compactMap { Int($0) }
      return words.count == 2 && numbers.count == 2 ? numbers : nil
    }
  }

  @Test func pasteTypesThePasteboardTextAtThePrompt() async throws {
    let host = makeHost()
    let pasteboard = makePrivatePasteboard(holding: "echo PASTED_$((6*7))")
    defer { pasteboard.releaseGlobally() }
    host.view.selectionPasteboard = pasteboard
    host.startShell()
    // Input typed before the shell sets up its line editing can be lost: wait for the prompt.
    try await wait { screenText(of: host).contains("$ ") }
    host.paste()
    // The paste reaches the shell a moment later; Enter must come after it.
    try await wait { screenText(of: host).contains("echo PASTED_$((6*7))") }
    host.view.send(txt: "\n")  // the paste has no newline: this runs it
    try await wait { screenText(of: host).contains("PASTED_42\n") }
    #expect(screenText(of: host).contains("PASTED_42\n"))
    endShell(of: host)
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
    endShell(of: host)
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
    endShell(of: host)
  }
}
