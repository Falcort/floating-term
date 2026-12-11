import AppKit
import Testing

@testable import GlassTerm

/// The hand-off between the camera morph's shape and the real panel, both ways, on the real
/// `TerminalPanel` (a subclass that never reaches the screen) with the morph pinned on any machine
/// and a clock that the test winds by hand. Every order given to a window, and every alpha given to
/// the panel's window, goes into one timeline. An alpha below 1 on a window switches its glass off
/// (plan #23), so the morph never gives one to the panel; nothing here puts a window on screen. They
/// start a real `/bin/sh` through `prepare`, so they belong to the serialized `TerminalHostTests`.
extension TerminalHostTests {
  private final class Timeline {
    var events: [String] = []
  }

  private struct Rig {
    let panel: UnshownPanel
    let clock: ManualClock
    let timeline: Timeline
  }

  private func makeMorphRig() throws -> Rig {
    _ = NSApplication.shared
    _ = try #require(NSScreen.main, "the panel needs a screen to place itself on")
    let clock = ManualClock()
    let timeline = Timeline()
    let animator = PanelAnimator(
      schedule: { delay, action in clock.schedule(delay, action) },
      order: { _, front in timeline.events.append(front ? "shape:up" : "shape:out") })
    let panel = UnshownPanel(shellPath: "/bin/sh", shapeAnimator: animator)
    panel.pinMorph = true
    panel.log = { timeline.events.append($0) }
    return Rig(panel: panel, clock: clock, timeline: timeline)
  }

  private func finishRig(_ rig: Rig) {
    rig.panel.terminalHost.view.processDelegate = nil
    killShell(of: rig.panel.terminalHost)
  }

  /// Shows the panel and lets the opening settle: the shape arrives, the hand-off runs.
  private func open(_ rig: Rig) {
    rig.panel.toggle()
    var index = 0
    while index < rig.clock.pending.count {
      rig.clock.fire(index)
      index += 1
    }
  }

  @Test func aMorphIsUsedWhateverTheMachine() throws {
    let rig = try makeMorphRig()
    rig.panel.toggle()
    #expect(rig.panel.shapeAnimator.shapeWindow != nil)
    #expect(rig.timeline.events.contains("shape:up"))  // the shape plays: a morph, not no animation
    finishRig(rig)
  }

  // MARK: Showing

  @Test func onShowThePanelIsUpAndKeyAtAlphaZeroWhileTheShapePlaysAndItsContentIsInvisible() throws
  {
    let rig = try makeMorphRig()
    rig.panel.toggle()
    #expect(rig.panel.alphaValue == 0)
    #expect(rig.panel.terminalHost.view.alphaValue == 0)
    #expect(rig.panel.orders.contains("front") && rig.panel.orders.contains("key"))
    finishRig(rig)
  }

  @Test func onShowThePanelTakesOverAtFullAlphaAndTheShapeWindowGoesInTheSameTurn() throws {
    let rig = try makeMorphRig()
    rig.panel.toggle()
    rig.timeline.events.removeAll()

    rig.clock.fire(0)  // the shape arrives: the hand-off runs
    // The panel's window goes to 1 first, then the shape window is taken away, with nothing in
    // between: one commit, so no frame shows the shape and the panel at full strength together,
    // and none shows neither.
    #expect(rig.timeline.events == ["panel:alpha=1.0", "shape:out"])
    #expect(rig.panel.phase == .opening)  // the content is still fading in

    rig.clock.fire(1)  // the content's fade ends
    #expect(rig.panel.phase == .open)
    #expect(rig.panel.terminalHost.view.alphaValue == 1)
    finishRig(rig)
  }

  @Test func theMorphNeverGivesThePanelsWindowAnAlphaBetweenZeroAndOne() throws {
    let rig = try makeMorphRig()
    open(rig)
    rig.panel.toggle()  // hides
    open(rig)  // and shows again
    let alphas = rig.timeline.events.filter { $0.hasPrefix("panel:alpha=") }
    #expect(!alphas.isEmpty)
    for event in alphas {
      #expect(event == "panel:alpha=0.0" || event == "panel:alpha=1.0")  // never a veil
    }
    finishRig(rig)
  }

  // MARK: Hiding

  @Test func onHideTheShapeWindowIsUpBeforeThePanelOrdersOutAndNothingIsBetweenThem() throws {
    let rig = try makeMorphRig()
    open(rig)
    #expect(rig.panel.phase == .open)
    rig.timeline.events.removeAll()

    rig.panel.toggle()  // hides
    #expect(rig.timeline.events == ["shape:up", "panel:out"])
    #expect(rig.panel.orders.last == "out")  // the panel still goes at once: the keyboard is back
    #expect(rig.panel.phase == .closing)
    #expect(rig.panel.terminalHost.view.alphaValue == 1)
    finishRig(rig)
  }

  @Test func theShapeOfAHideStartsOnThePanelsFrameAndRadii() throws {
    let rig = try makeMorphRig()
    open(rig)
    rig.panel.toggle()  // hides: the shape starts where the panel is
    let glass = rig.panel.shapeAnimator.glass
    let screen = try #require(rig.panel.screen ?? NSScreen.main)
    let expected = rig.panel.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
    #expect(abs(glass.frame.minX - expected.minX) <= 1)
    #expect(abs(glass.frame.minY - expected.minY) <= 1)
    #expect(abs(glass.frame.width - expected.width) <= 1)
    #expect(abs(glass.frame.height - expected.height) <= 1)
    #expect(glass.radii == rig.panel.cornerRadii)
    #expect(glass.alphaValue == 1)
    finishRig(rig)
  }

  // MARK: Reversing midway

  @Test func aReverseMidwayShowsNoVeilAndJumpsNowhere() throws {
    let rig = try makeMorphRig()
    rig.panel.toggle()  // shows
    let animator = rig.panel.shapeAnimator
    animator.apply(t: 0.4)  // the shape is 40 % of the way
    let glass = animator.glass
    let before = glass.frame

    rig.panel.toggle()  // Cmd+` again: it turns round
    #expect(rig.panel.phase == .closing)
    #expect(animator.progress == 0.4)  // it goes back from where it was, with no jump
    #expect(glass.frame == before)
    #expect(glass.alphaValue == 1)  // glass, at full opacity

    rig.panel.toggle()  // and again: it turns round once more
    #expect(rig.panel.phase == .opening)
    #expect(animator.progress == 0.4)
    #expect(glass.frame == before)
    #expect(glass.alphaValue == 1)
    // The panel's window never took an alpha between 0 and 1 meanwhile.
    for event in rig.timeline.events where event.hasPrefix("panel:alpha=") {
      #expect(event == "panel:alpha=0.0" || event == "panel:alpha=1.0")
    }
    finishRig(rig)
  }

  @Test func theContentIsFullyOpaqueAgainOnceHidden() throws {
    let rig = try makeMorphRig()
    rig.panel.toggle()
    #expect(rig.panel.terminalHost.view.alphaValue == 0)
    rig.panel.toggle()  // hidden before the shape arrived
    #expect(rig.panel.terminalHost.view.alphaValue == 1)
    finishRig(rig)
  }
}
