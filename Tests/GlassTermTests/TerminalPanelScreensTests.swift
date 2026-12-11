import AppKit
import Testing

@testable import GlassTerm

/// Hiding on focus loss, and following the screens, on the real `TerminalPanel` (a subclass that
/// never reaches the screen) with a clock that the test winds by hand. They start a real `/bin/sh`
/// through `prepare`, so they belong to the serialized `TerminalHostTests`.
extension TerminalHostTests {
  private struct Rig {
    let panel: UnshownPanel
    let clock: ManualClock
    let shapeOrders: ShapeOrders
  }

  /// The orders given to the shape window: `true` is put up, `false` is taken away.
  private final class ShapeOrders {
    var values: [Bool] = []
  }

  private func makeRig(hidesOnFocusLoss: Bool = true) throws -> Rig {
    _ = NSApplication.shared
    _ = try #require(NSScreen.main, "the panel needs a screen to place itself on")
    let clock = ManualClock()
    let orders = ShapeOrders()
    let animator = PanelAnimator(
      schedule: { delay, action in clock.schedule(delay, action) },
      order: { _, front in orders.values.append(front) })
    let panel = UnshownPanel(
      shellPath: "/bin/sh", shapeAnimator: animator, hidesOnFocusLoss: hidesOnFocusLoss)
    return Rig(panel: panel, clock: clock, shapeOrders: orders)
  }

  private func finish(_ rig: Rig) {
    rig.panel.terminalHost.view.processDelegate = nil
    killShell(of: rig.panel.terminalHost)
  }

  /// Shows the panel and lets its animation settle: the phase is then `.open`.
  private func open(_ rig: Rig) {
    rig.panel.toggle()
    fireAll(rig)
  }

  /// Fires everything scheduled, including what firing schedules in turn (the hand-off's settle).
  private func fireAll(_ rig: Rig) {
    var index = 0
    while index < rig.clock.pending.count {
      rig.clock.fire(index)
      index += 1
    }
  }

  // MARK: Hiding on focus loss

  @Test func anOpeningPanelThatResignsKeyHides() throws {
    let rig = try makeRig()
    rig.panel.toggle()
    #expect(rig.panel.phase == .opening)
    rig.panel.orders.removeAll()
    rig.panel.resignKey()
    #expect(rig.panel.phase == .closing)
    #expect(rig.panel.orders == ["out"])
    finish(rig)
  }

  @Test func anOpenPanelThatResignsKeyHides() throws {
    let rig = try makeRig()
    open(rig)
    #expect(rig.panel.phase == .open)
    rig.panel.resignKey()
    #expect(rig.panel.phase == .closing)
    #expect(rig.panel.orders.last == "out")
    finish(rig)
  }

  @Test func withTheSettingOffAPanelThatResignsKeyStaysUp() throws {
    let rig = try makeRig(hidesOnFocusLoss: false)
    rig.panel.toggle()
    rig.panel.resignKey()
    #expect(rig.panel.phase == .opening)
    fireAll(rig)  // the animation settles: open
    rig.panel.resignKey()
    #expect(rig.panel.phase == .open)
    #expect(!rig.panel.orders.contains("out"))
    finish(rig)
  }

  @Test func aHiddenPanelThatResignsKeyDoesNothing() throws {
    let rig = try makeRig()
    rig.panel.resignKey()
    #expect(rig.panel.phase == .hidden)
    #expect(rig.panel.orders.isEmpty)
    finish(rig)
  }

  @Test func aClosingPanelThatResignsKeyIsNotHiddenAgain() throws {
    let rig = try makeRig()
    open(rig)
    rig.panel.toggle()  // hides: it resigns key once more as it goes
    #expect(rig.panel.phase == .closing)
    let orders = rig.panel.orders
    rig.panel.resignKey()
    #expect(rig.panel.phase == .closing)
    #expect(rig.panel.orders == orders)
    finish(rig)
  }

  @Test func nothingInsideThePanelHidesIt() throws {
    let rig = try makeRig()
    open(rig)
    rig.panel.cancelOperation(nil)  // Escape reaches the terminal, never hides
    rig.panel.perform(.selectAll)
    rig.panel.perform(.biggerFont)
    rig.panel.perform(.smallerFont)
    #expect(rig.panel.phase == .open)
    #expect(!rig.panel.orders.contains("out"))
    finish(rig)
  }

  @Test func aResignKeyWhileThePanelIsBeingPlacedDoesNotHide() throws {
    let rig = try makeRig()
    open(rig)
    let panel = rig.panel
    var duringPlacement: Bool?
    panel.duringSetFrame = {
      duringPlacement = panel.isBeingPlaced
      panel.resignKey()  // lowering the level can make a key panel resign for a moment
    }
    panel.move(to: panel.frame.offsetBy(dx: 60, dy: 0))
    #expect(duringPlacement == true)
    #expect(panel.phase == .open)
    #expect(!panel.isBeingPlaced)
    panel.duringSetFrame = nil
    panel.resignKey()  // once placed, a real loss of the keyboard hides again
    #expect(panel.phase == .closing)
    finish(rig)
  }

  // MARK: Following the screens

  @Test func anOpenPanelIsPutInItsPlaceAgainWithNoAnimation() throws {
    let rig = try makeRig()
    open(rig)
    let placed = rig.panel.frame
    rig.panel.dockHeight = 70  // the Dock shows: the visible frame starts higher
    let pending = rig.clock.pending.count
    rig.panel.screensChanged()
    #expect(rig.panel.phase == .open)
    #expect(TerminalPanel.needsMove(from: placed, to: rig.panel.frame))
    #expect(abs(rig.panel.frame.minY - (placed.minY + 70)) <= 1)
    #expect(rig.clock.pending.count == pending)  // nothing was animated
    #expect(rig.panel.alphaValue == 1)
    rig.panel.dockHeight = 0  // and back
    rig.panel.screensChanged()
    #expect(!TerminalPanel.needsMove(from: placed, to: rig.panel.frame))
    finish(rig)
  }

  @Test func aHideAfterAReplaceStartsFromTheNewFrame() throws {
    let rig = try makeRig()
    open(rig)
    rig.panel.dockHeight = 70
    rig.panel.screensChanged()
    let screen = try #require(rig.panel.screen ?? NSScreen.main)
    rig.panel.toggle()  // hides: the shape plays backwards from the panel's frame
    #expect(rig.panel.phase == .closing)
    // At the start of the closing the shape is the panel's end state, in the shape window's
    // coordinates (the screen's own). Rebuilt after the re-place, it is the new frame.
    let shape = rig.panel.shapeAnimator.glass.frame
    let expected = rig.panel.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
    #expect(abs(shape.minY - expected.minY) <= 1)
    #expect(abs(shape.height - expected.height) <= 1)
    finish(rig)
  }

  @Test func anOpeningFinishedEarlyLeavesNoLaterFinishOrWatchdogActing() throws {
    let rig = try makeRig()
    rig.panel.toggle()
    #expect(rig.panel.phase == .opening)
    #expect(rig.panel.alphaValue == 0)

    rig.panel.screensChanged()
    #expect(rig.panel.phase == .open)
    #expect(rig.panel.alphaValue == 1)
    #expect(rig.shapeOrders.values.last == false)  // the shape window is gone
    #expect(rig.panel.shapeAnimator.progress == 1)

    // The watchdog, the hand-off and anything else that was pending now do nothing.
    let ordersBefore = rig.shapeOrders.values
    fireAll(rig)
    #expect(rig.panel.phase == .open)
    #expect(rig.panel.alphaValue == 1)
    #expect(rig.shapeOrders.values == ordersBefore)
    finish(rig)
  }

  @Test func aHiddenPanelIsLeftAloneByAScreenChange() throws {
    let rig = try makeRig()
    rig.panel.screensChanged()
    #expect(rig.panel.phase == .hidden)
    #expect(rig.panel.orders.isEmpty)
    #expect(rig.panel.frame == .zero)  // not placed: the next show does it
    finish(rig)
  }

  @Test func aClosingPanelIsLeftAloneByAScreenChange() throws {
    let rig = try makeRig()
    open(rig)
    rig.panel.toggle()
    #expect(rig.panel.phase == .closing)
    let frame = rig.panel.frame
    let orders = rig.panel.orders
    rig.panel.dockHeight = 70
    rig.panel.screensChanged()
    #expect(rig.panel.phase == .closing)
    #expect(rig.panel.frame == frame)
    #expect(rig.panel.orders == orders)
    finish(rig)
  }

  @Test func withNoScreenAScreenChangeDoesNothingAndDoesNotCrash() throws {
    let rig = try makeRig()
    open(rig)
    let frame = rig.panel.frame
    rig.panel.screens = []
    rig.panel.screensChanged()
    #expect(rig.panel.phase == .open)
    #expect(rig.panel.frame == frame)
    finish(rig)
  }

  // MARK: The launch show

  @Test func aLaunchShowWithNoScreenWaitsForTheFirstScreenThenShowsWithItsMessage() throws {
    let rig = try makeRig()
    rig.panel.screens = []  // no display at launch
    rig.panel.startupMessage = "Cmd+` couldn't be registered.\r\n"
    rig.panel.prepare(showing: true)  // the failed shortcut asks to show
    #expect(rig.panel.showPending)
    #expect(rig.panel.phase == .hidden)
    #expect(rig.panel.terminalHost.shellStarts == 0)  // no shell yet
    #expect(rig.panel.orders.isEmpty)

    rig.panel.screensChanged()  // still no screen: nothing
    #expect(rig.panel.showPending)
    #expect(rig.panel.orders.isEmpty)

    rig.panel.screens = nil  // a display is connected
    rig.panel.screensChanged()
    #expect(!rig.panel.showPending)
    #expect(rig.panel.phase == .open)  // as at launch: no animation
    #expect(rig.panel.orders.contains("front"))
    #expect(rig.panel.terminalHost.shellStarts == 1)
    #expect(screenText(of: rig.panel.terminalHost).contains("couldn't be registered"))
    finish(rig)
  }

  @Test func aPressWithNoDisplayIsDroppedAndDoesNotPopThePanelUpLater() throws {
    let rig = try makeRig()
    rig.panel.screens = []
    rig.panel.toggle()
    #expect(!rig.panel.showPending)
    #expect(rig.panel.phase == .hidden)

    rig.panel.screens = nil
    rig.panel.screensChanged()
    #expect(rig.panel.phase == .hidden)
    #expect(rig.panel.orders.isEmpty)
    finish(rig)
  }

  @Test func aLaunchShowWithAScreenIsNotPending() throws {
    let rig = try makeRig()
    rig.panel.prepare(showing: true)
    #expect(!rig.panel.showPending)
    #expect(rig.panel.phase == .open)
    finish(rig)
  }
}
