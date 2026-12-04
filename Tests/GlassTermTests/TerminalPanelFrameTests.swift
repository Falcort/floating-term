import AppKit
import Testing

@testable import GlassTerm

@MainActor
struct TerminalPanelFrameTests {
  private func expectFrame(
    _ frame: NSRect, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat,
    sourceLocation: SourceLocation = #_sourceLocation
  ) {
    let tolerance: CGFloat = 0.001
    #expect(abs(frame.minX - x) < tolerance, sourceLocation: sourceLocation)
    #expect(abs(frame.minY - y) < tolerance, sourceLocation: sourceLocation)
    #expect(abs(frame.width - width) < tolerance, sourceLocation: sourceLocation)
    #expect(abs(frame.height - height) < tolerance, sourceLocation: sourceLocation)
  }

  /// Primary screen with the Dock at the bottom: the visible frame starts above y = 0.
  @Test func primaryScreenWithDockAtTheBottom() {
    let visibleFrame = NSRect(x: 0, y: 70, width: 1512, height: 880)
    let frame = TerminalPanel.frame(in: visibleFrame, widthRatio: 0.30, margin: 8)
    expectFrame(frame, x: 8, y: 78, width: 437.6, height: 864)
  }

  /// Secondary screen placed to the left of the primary one: negative origin.
  @Test func secondaryScreenWithNegativeMinX() {
    let visibleFrame = NSRect(x: -1920, y: 0, width: 1920, height: 1055)
    let frame = TerminalPanel.frame(in: visibleFrame, widthRatio: 0.30, margin: 8)
    expectFrame(frame, x: -1912, y: 8, width: 560, height: 1039)
  }
}
