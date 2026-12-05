import AppKit
import Testing

@testable import GlassTerm

struct TerminalPanelMoveTests {
  private let frame = NSRect(x: 8, y: 8, width: 588.8, height: 932)

  @Test func theRoundedFrameAppKitReadsBackIsNoMove() {
    // 588.8 pt reads back as 589: the pixel rounding of the window server.
    let readBack = NSRect(x: 8, y: 8, width: 589, height: 932)
    #expect(!TerminalPanel.needsMove(from: readBack, to: frame))
    #expect(!TerminalPanel.needsMove(from: frame, to: frame))
  }

  @Test func aDifferenceOfMoreThanAPointInAnyValueIsAMove() {
    // The Dock shown: the visible frame starts 70 pt higher.
    #expect(TerminalPanel.needsMove(from: frame, to: frame.offsetBy(dx: 0, dy: 70)))
    // Another screen, to the left of this one.
    #expect(TerminalPanel.needsMove(from: frame, to: frame.offsetBy(dx: -1920, dy: 0)))
    #expect(TerminalPanel.needsMove(from: frame, to: NSRect(x: 8, y: 8, width: 700, height: 932)))
    #expect(TerminalPanel.needsMove(from: frame, to: NSRect(x: 8, y: 8, width: 588.8, height: 862)))
  }

  @Test func theFirstFrameIsAMove() {
    #expect(TerminalPanel.needsMove(from: .zero, to: frame))
  }
}
