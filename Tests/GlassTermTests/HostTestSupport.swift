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

/// A clock that the test winds by hand: it records what the animator schedules and runs it on demand.
@MainActor
final class ManualClock {
  var pending: [(delay: Double, action: @MainActor () -> Void)] = []

  func schedule(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
    pending.append((delay, action))
  }

  /// Runs what was scheduled `index`-th.
  func fire(_ index: Int) { pending[index].action() }
}

/// A panel that is never shown: it records the orders it is given instead of putting itself on
/// screen, and never takes the keyboard.
@MainActor
final class UnshownPanel: TerminalPanel {
  var orders: [String] = []

  /// The screens the panel sees: `nil` for the real ones, `[]` for none.
  var screens: [NSScreen]?
  override var connectedScreens: [NSScreen] { screens ?? super.connectedScreens }

  /// Moves the placement up by this many points, as a Dock that shows does.
  var dockHeight: CGFloat = 0
  override func placementFrame(for screen: NSScreen) -> NSRect {
    var frame = super.placementFrame(for: screen)
    frame.origin.y += dockHeight
    frame.size.height -= dockHeight
    return frame
  }

  /// Runs inside `setFrame`, where `move(to:)` has lowered the level.
  var duringSetFrame: (() -> Void)?
  override func setFrame(_ frameRect: NSRect, display flag: Bool) {
    duringSetFrame?()
    super.setFrame(frameRect, display: flag)
  }

  override func orderFrontRegardless() { orders.append("front") }
  override func makeKey() { orders.append("key") }
  override func orderOut(_ sender: Any?) { orders.append("out") }
}
