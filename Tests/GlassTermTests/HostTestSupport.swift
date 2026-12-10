import AppKit

@testable import GlassTerm
@testable import SwiftTerm

/// Everything the terminal shows, scrollback included, as one text.
@MainActor
func screenText(of host: TerminalHost) -> String {
  host.selectAll()
  return host.view.getSelection() ?? ""
}

/// A private, uniquely named pasteboard that holds `content`, for the view's `selectionPasteboard`
/// (it defaults to `NSPasteboard.general`, which no test may use). Release it with
/// `releaseGlobally()` at the end of the test.
@MainActor
func makePrivatePasteboard(holding content: String) -> NSPasteboard {
  let pasteboard = NSPasteboard(name: NSPasteboard.Name("glassterm-test-\(UUID().uuidString)"))
  pasteboard.clearContents()
  pasteboard.setString(content, forType: .string)
  return pasteboard
}
