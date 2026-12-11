import AppKit
import Testing

@testable import GlassTerm

/// The screen choice and the reaction to a change of the screens: pure, with made-up frames.
struct ScreensTests {
  // The MacBook Pro's display, and an external one to the right of it.
  private let mac = NSRect(x: 0, y: 0, width: 1512, height: 982)
  private let external = NSRect(x: 1512, y: -100, width: 1920, height: 1080)

  private func index(_ frames: [NSRect], _ mouse: NSPoint, main: Int? = 0) -> Int? {
    ScreenChoice.index(frames: frames, mouse: mouse, mainIndex: main)
  }

  // MARK: The screen under the mouse

  @Test func noScreenMeansNoChoice() {
    #expect(index([], NSPoint(x: 10, y: 10), main: nil) == nil)
    #expect(index([], NSPoint(x: 10, y: 10), main: 0) == nil)
  }

  @Test func oneScreenIsTheChoiceWhereverTheMouseIs() {
    #expect(index([mac], NSPoint(x: 100, y: 100)) == 0)
    #expect(index([mac], NSPoint(x: 5000, y: 5000)) == 0)  // off every screen: the main one
    #expect(index([mac], NSPoint(x: 5000, y: 5000), main: nil) == 0)  // no main: the first
  }

  @Test func twoScreensTheOneThatHoldsTheMouseWins() {
    #expect(index([mac, external], NSPoint(x: 100, y: 100)) == 0)
    #expect(index([mac, external], NSPoint(x: 2000, y: 100)) == 1)
    #expect(index([external, mac], NSPoint(x: 100, y: 100)) == 1)
  }

  @Test func aPointOnTheTopOrRightEdgeOfAScreenIsStillOnIt() {
    // `NSRect.contains` leaves out maxX and maxY, and `NSEvent.mouseLocation` can sit on them.
    #expect(index([mac], NSPoint(x: 700, y: mac.maxY)) == 0)
    #expect(index([mac], NSPoint(x: mac.maxX, y: 300)) == 0)
    #expect(index([mac], NSPoint(x: mac.maxX, y: mac.maxY)) == 0)
    // On the far edge of the right screen, with the main screen being the other one.
    #expect(index([mac, external], NSPoint(x: external.maxX, y: 0)) == 1)
    #expect(index([external, mac], NSPoint(x: external.maxX, y: 0), main: 1) == 0)
  }

  @Test func aPointOnTheEdgeSharedByTwoScreensGoesToTheOneThatStrictlyHoldsIt() {
    // x = 1512 is the Mac's maxX and the external display's minX: the external one holds it.
    let shared = NSPoint(x: 1512, y: 100)
    #expect(index([mac, external], shared) == 1)
    #expect(index([external, mac], shared, main: 1) == 0)
  }

  @Test func aPointOnNoScreenFallsBackToTheMainScreenThenTheFirst() {
    let away = NSPoint(x: -4000, y: -4000)
    #expect(index([mac, external], away, main: 1) == 1)
    #expect(index([mac, external], away, main: nil) == 0)
    #expect(index([mac, external], away, main: 7) == 0)  // a main index that matches no frame
  }

  // MARK: The screen to keep when the screens change

  @Test func theDisplayThePanelWasPlacedOnIsKeptWhileItIsConnected() {
    #expect(ScreenChoice.replacementIndex(displayIDs: [1, 2], current: 2, underMouse: 0) == 1)
    #expect(ScreenChoice.replacementIndex(displayIDs: [2, 1], current: 2, underMouse: 1) == 0)
  }

  @Test func aDisplayThatWentAwayLeavesTheScreenUnderTheMouse() {
    #expect(ScreenChoice.replacementIndex(displayIDs: [1], current: 2, underMouse: 0) == 0)
    #expect(ScreenChoice.replacementIndex(displayIDs: [1, 3], current: nil, underMouse: 1) == 1)
    #expect(ScreenChoice.replacementIndex(displayIDs: [], current: 2, underMouse: nil) == nil)
    #expect(ScreenChoice.replacementIndex(displayIDs: [nil], current: 2, underMouse: 0) == 0)
  }

  // MARK: The reaction

  private func reaction(_ phase: PanelPhase, pending: Bool = false, screen: Bool = true)
    -> ScreenChange.Reaction
  {
    ScreenChange.reaction(phase: phase, showPending: pending, hasScreen: screen)
  }

  @Test func anOpenPanelIsPutInItsPlaceAgain() {
    #expect(reaction(.open) == .replace)
  }

  @Test func anOpeningPanelIsFinishedThenPutInItsPlace() {
    #expect(reaction(.opening) == .finishOpeningThenReplace)
  }

  @Test func aHiddenOrClosingPanelWaitsForItsNextShow() {
    #expect(reaction(.hidden) == .nothing)
    #expect(reaction(.closing) == .nothing)
  }

  @Test func theLaunchShowIsDoneAsSoonAsAScreenComes() {
    #expect(reaction(.hidden, pending: true) == .showNow)
  }

  @Test func withNoScreenNothingHappensWhateverTheState() {
    for phase in [PanelPhase.hidden, .opening, .open, .closing] {
      #expect(reaction(phase, screen: false) == .nothing)
      #expect(reaction(phase, pending: true, screen: false) == .nothing)
    }
  }
}
