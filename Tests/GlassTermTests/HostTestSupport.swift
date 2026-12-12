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

  /// Every order and every window alpha, in one timeline with the shape window's (the test's own
  /// `order` closure for the animator appends to the same log).
  var log: ((String) -> Void)?

  override func orderFrontRegardless() {
    orders.append("front")
    log?("panel:front")
  }
  /// Runs inside `makeKey()`, where AppKit makes the previous key window resign (the opening
  /// shape, at the hand-off).
  var onMakeKey: (() -> Void)?
  override func makeKey() {
    orders.append("key")
    log?("panel:key")
    onMakeKey?()
  }

  /// The key events that reach the panel, through `sendEvent` (where the opening shape forwards
  /// them) and `performKeyEquivalent`, in order.
  var sentEvents: [NSEvent] = []
  var keyEquivalents: [NSEvent] = []
  override func sendEvent(_ event: NSEvent) {
    sentEvents.append(event)
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    keyEquivalents.append(event)
    return true
  }
  override func orderOut(_ sender: Any?) {
    orders.append("out")
    log?("panel:out")
  }
  override var alphaValue: CGFloat {
    didSet { log?("panel:alpha=\(alphaValue)") }
  }

  /// Pins the kind of animation on any machine: a cutout at the top centre of the screen for the
  /// morph, none for the slide, and Reduce Motion on or off.
  var pinned: AnimationKind?
  override func cutout(on screen: NSScreen) -> NSRect? {
    guard let pinned else { return super.cutout(on: screen) }
    switch pinned {
    case .morph:
      return NSRect(
        x: screen.frame.midX - 29.5, y: screen.frame.maxY - 40, width: 59, height: 40)
    case .slide, .fade: return nil
    case .none: return super.cutout(on: screen)
    }
  }
  override var reduceMotion: Bool {
    guard let pinned else { return super.reduceMotion }
    switch pinned {
    case .fade: return true
    case .morph, .slide: return false
    case .none: return super.reduceMotion
    }
  }
}
