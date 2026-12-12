import AppKit
import Testing

@testable import GlassTerm

/// Showing and hiding the real `TerminalPanel` (a subclass that never reaches the screen) on a clock
/// that the test winds by hand, with no display link ever firing: the case the watchdog is for. They
/// start a real `/bin/sh` through `prepare`, so they belong to the serialized `TerminalHostTests`.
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

  private func makeRig() throws -> Rig {
    _ = NSApplication.shared
    _ = try #require(NSScreen.main, "the panel needs a screen to place itself on")
    let clock = ManualClock()
    let orders = ShapeOrders()
    let animator = PanelAnimator(
      schedule: { delay, action in clock.schedule(delay, action) },
      order: { _, front in orders.values.append(front) })
    let panel = UnshownPanel(shellPath: "/bin/sh", shapeAnimator: animator)
    return Rig(panel: panel, clock: clock, shapeOrders: orders)
  }

  private func finish(_ rig: Rig) {
    rig.panel.terminalHost.view.processDelegate = nil
    killShell(of: rig.panel.terminalHost)
  }

  @Test func ifNoFrameEverComesTheWatchdogLeavesAnOpenOpaquePanel() throws {
    let rig = try makeRig()
    rig.panel.toggle()  // shows
    #expect(rig.panel.phase == .opening)
    #expect(rig.panel.alphaValue == 0)  // the shape is meant to play
    // The panel is not key while the shape plays: the opening shape holds the keyboard.
    #expect(!rig.panel.orders.contains("key"))
    #expect(rig.shapeOrders.values == [true])
    #expect(rig.clock.pending.count == 1)  // the watchdog
    // The play's length, the hand-off after it, and the margin.
    #expect(
      rig.clock.pending[0].delay
        >= Config.fallbackAnimationDuration + Config.animationWatchdogMargin)

    rig.clock.fire(0)  // no display-link frame came
    #expect(rig.panel.phase == .opening)  // the hand-off is still ahead
    #expect(rig.clock.pending.count == 2)

    rig.clock.fire(1)  // the hand-off's end
    #expect(rig.panel.phase == .open)  // settled
    #expect(rig.panel.alphaValue == 1)  // not stuck invisible
    #expect(rig.panel.orders.contains("key"))  // and key, as the hand-off makes it
    #expect(rig.shapeOrders.values == [true, false])  // the shape window is gone
    finish(rig)
  }

  @Test func ifNoFrameEverComesAHideStillSettlesHiddenAndTheShapeWindowGoes() throws {
    let rig = try makeRig()
    rig.panel.toggle()
    rig.clock.fire(0)
    rig.clock.fire(1)
    #expect(rig.panel.phase == .open)
    rig.panel.orders.removeAll()

    rig.panel.toggle()  // hides
    #expect(rig.panel.phase == .closing)
    #expect(rig.panel.orders == ["out"])  // the panel goes at once: the keyboard is back
    #expect(rig.shapeOrders.values == [true, false, true])  // the shape plays backwards
    #expect(rig.clock.pending.count == 3)

    rig.clock.fire(2)  // the watchdog
    #expect(rig.panel.phase == .hidden)
    #expect(rig.shapeOrders.values == [true, false, true, false])
    finish(rig)
  }

  @Test func aWatchdogDoesNothingAfterANormalFinish() throws {
    let rig = try makeRig()
    rig.panel.toggle()
    rig.panel.shapeAnimator.finish()  // a normal end, from the last frame
    #expect(rig.clock.pending.count == 2)  // the watchdog, and the hand-off's settle
    #expect(rig.panel.phase == .opening)

    rig.clock.fire(0)  // the watchdog comes late: nothing more is scheduled
    #expect(rig.clock.pending.count == 2)
    #expect(rig.panel.phase == .opening)

    rig.clock.fire(1)
    #expect(rig.panel.phase == .open)
    finish(rig)
  }

  @Test func aPressWhileHidingTurnsItIntoAShowAndTheOlderWatchdogDoesNothing() throws {
    let rig = try makeRig()
    rig.panel.toggle()
    rig.clock.fire(0)
    rig.clock.fire(1)
    rig.panel.toggle()  // hides: its watchdog is pending[2]
    #expect(rig.panel.phase == .closing)

    rig.panel.toggle()  // pressed again while hiding: a show, not a second one on top
    #expect(rig.panel.phase == .opening)
    #expect(rig.panel.alphaValue == 0)
    #expect(rig.clock.pending.count == 4)  // the show's own watchdog is pending[3]

    rig.clock.fire(2)  // the hide's watchdog: a newer animation runs
    #expect(rig.panel.phase == .opening)

    rig.clock.fire(3)
    rig.clock.fire(4)
    #expect(rig.panel.phase == .open)
    #expect(rig.panel.alphaValue == 1)
    finish(rig)
  }

  @Test func aSettleFromAnOlderShowDoesNothingOnceAHideStarted() throws {
    let rig = try makeRig()
    rig.panel.toggle()
    rig.clock.fire(0)  // the shape arrived: the hand-off's settle is pending[1]
    rig.panel.toggle()  // hides before the hand-off ended
    #expect(rig.panel.phase == .closing)

    rig.clock.fire(1)  // the older settle must not make the panel "open" again
    #expect(rig.panel.phase == .closing)
    finish(rig)
  }
}
