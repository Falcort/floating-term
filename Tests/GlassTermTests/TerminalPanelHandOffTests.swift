import AppKit
import Testing

@testable import GlassTerm

/// The hand-off between the shape and the real panel, both ways, and Reduce Motion's, on the real
/// `TerminalPanel` (a subclass that never reaches the screen) with the kind of animation pinned on
/// any machine and a clock that the test winds by hand. Every order given to a window, and every
/// alpha given to the panel's window, goes into one timeline. The rule (plan #23): a visible glass
/// is never at an alpha strictly between 0 and 1, on its view or on its window, because that
/// switches the glass off. So the panel's window is at 0 while hidden and 1 once it has taken over,
/// and nothing else; nothing here puts a window on screen. They start a real `/bin/sh` through
/// `prepare`, so they belong to the serialized `TerminalHostTests`.
extension TerminalHostTests {
  private final class Timeline {
    var events: [String] = []
  }

  private struct Rig {
    let panel: UnshownPanel
    let clock: ManualClock
    let timeline: Timeline
  }

  private func makeRig(_ kind: AnimationKind) throws -> Rig {
    _ = NSApplication.shared
    _ = try #require(NSScreen.main, "the panel needs a screen to place itself on")
    let clock = ManualClock()
    let timeline = Timeline()
    let animator = PanelAnimator(
      schedule: { delay, action in clock.schedule(delay, action) },
      order: { _, front in timeline.events.append(front ? "shape:up" : "shape:out") })
    let panel = UnshownPanel(shellPath: "/bin/sh", shapeAnimator: animator)
    panel.pinned = kind
    panel.log = { timeline.events.append($0) }
    return Rig(panel: panel, clock: clock, timeline: timeline)
  }

  private func finishRig(_ rig: Rig) {
    rig.panel.terminalHost.view.processDelegate = nil
    killShell(of: rig.panel.terminalHost)
  }

  /// Fires everything scheduled, including what firing schedules in turn: the shape arrives, the
  /// hand-off runs, the content's fade ends.
  private func settle(_ rig: Rig) {
    var index = 0
    while index < rig.clock.pending.count {
      rig.clock.fire(index)
      index += 1
    }
  }

  private var shapeKinds: [AnimationKind] { [.morph, .slide] }

  private func expectNoVeil(_ rig: Rig) {
    for event in rig.timeline.events where event.hasPrefix("panel:alpha=") {
      #expect(event == "panel:alpha=0.0" || event == "panel:alpha=1.0")
    }
    #expect(rig.panel.shapeAnimator.shapeWindow?.alphaValue == 1)
    #expect(rig.panel.shapeAnimator.glass.alphaValue == 1)
  }

  // MARK: Showing, with a shape

  @Test func aShapeKindPlaysAShapeOnAnyMachine() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.timeline.events.contains("shape:up"))
      finishRig(rig)
    }
  }

  @Test func onShowThePanelIsUpAndKeyAtAlphaZeroWhileTheShapePlaysAndItsContentIsInvisible() throws
  {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.panel.alphaValue == 0)
      #expect(rig.panel.terminalHost.view.alphaValue == 0)
      #expect(rig.panel.orders.contains("front") && rig.panel.orders.contains("key"))
      finishRig(rig)
    }
  }

  @Test func onShowThePanelTakesOverAtFullAlphaAndTheShapeWindowGoesInTheSameTurn() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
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
  }

  @Test func neitherTheGlassNorItsWindowIsEverBetweenZeroAndOne() throws {
    for kind in shapeKinds + [.fade] {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      settle(rig)
      rig.panel.toggle()  // hides
      settle(rig)
      rig.panel.toggle()  // and shows again
      settle(rig)
      expectNoVeil(rig)
      finishRig(rig)
    }
  }

  // MARK: Hiding, with a shape

  @Test func onHideTheShapeWindowIsUpBeforeThePanelOrdersOutAndNothingIsBetweenThem() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      settle(rig)
      #expect(rig.panel.phase == .open)
      rig.timeline.events.removeAll()

      rig.panel.toggle()  // hides
      #expect(rig.timeline.events == ["shape:up", "panel:out"])
      #expect(rig.panel.orders.last == "out")  // the panel still goes at once: the keyboard is back
      #expect(rig.panel.phase == .closing)
      #expect(rig.panel.terminalHost.view.alphaValue == 1)
      finishRig(rig)
    }
  }

  @Test func theShapeOfAHideStartsOnThePanelsFrameAndRadii() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      settle(rig)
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
  }

  // MARK: Reversing midway

  @Test func aReverseMidwayShowsNoVeilAndJumpsNowhere() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()  // shows
      let animator = rig.panel.shapeAnimator
      animator.apply(t: 0.4)  // the shape is 40 % of the way
      let glass = animator.glass
      let before = glass.frame

      rig.panel.toggle()  // Cmd+` again: it turns round
      #expect(rig.panel.phase == .closing)
      #expect(animator.progress == 0.4)  // it goes back from where it was, with no jump
      #expect(glass.frame == before)

      rig.panel.toggle()  // and again: it turns round once more
      #expect(rig.panel.phase == .opening)
      #expect(animator.progress == 0.4)
      #expect(glass.frame == before)
      expectNoVeil(rig)
      finishRig(rig)
    }
  }

  @Test func theContentIsFullyOpaqueAgainOnceHidden() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.panel.terminalHost.view.alphaValue == 0)
      rig.panel.toggle()  // hidden before the shape arrived
      #expect(rig.panel.terminalHost.view.alphaValue == 1)
      finishRig(rig)
    }
  }

  // MARK: A press during the text's fade

  /// After the shape has gone, the text still fades in for `Config.fallbackAnimationDuration` and the
  /// phase is still `.opening`. A press then must close like any other hide: the shape window up at
  /// `t = 1` on the panel's frame before the panel orders out, then a play from 1 to 0.
  @Test func aPressDuringTheTextsFadeClosesLikeAnyOtherHide() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      rig.clock.fire(0)  // the shape arrives: the hand-off runs, the text starts to fade in
      #expect(rig.panel.phase == .opening)
      let animator = rig.panel.shapeAnimator
      #expect(animator.progress == 1)
      rig.timeline.events.removeAll()
      let pending = rig.clock.pending.count

      rig.panel.toggle()  // pressed before the fade settles
      #expect(rig.panel.phase == .closing)
      #expect(rig.timeline.events == ["shape:up", "panel:out"])  // the shape up, then the panel out
      #expect(animator.progress == 1)  // the play starts at t = 1...
      #expect(rig.clock.pending.count == pending + 1)  // ...with its own watchdog
      // The shape is drawn on the panel's frame, at full opacity.
      let glass = animator.glass
      let screen = try #require(rig.panel.screen ?? NSScreen.main)
      let expected = rig.panel.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
      #expect(abs(glass.frame.width - expected.width) <= 1)
      #expect(glass.alphaValue == 1)

      settle(rig)  // the older settle does nothing, the play's watchdog ends it
      #expect(rig.panel.phase == .hidden)
      #expect(rig.timeline.events.last == "shape:out")
      expectNoVeil(rig)
      finishRig(rig)
    }
  }

  // MARK: A display change during an opening

  /// `show()` puts the terminal's content at 0. When a screen change cuts the opening short, the
  /// hand-off never runs (its generation is stale), so `finishOpeningNow` is the only thing that
  /// makes the text visible again.
  @Test func aScreenChangeDuringAnOpeningLeavesAnOpenPanelWithVisibleText() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.panel.phase == .opening)
      #expect(rig.panel.terminalHost.view.alphaValue == 0)

      rig.panel.screensChanged()  // a Dock toggle during the opening: it is finished at once
      #expect(rig.panel.phase == .open)
      #expect(rig.panel.alphaValue == 1)
      #expect(rig.panel.terminalHost.view.alphaValue == 1)

      settle(rig)  // the older hand-off and watchdog do nothing
      #expect(rig.panel.phase == .open)
      #expect(rig.panel.terminalHost.view.alphaValue == 1)
      expectNoVeil(rig)
      finishRig(rig)
    }
  }

  // MARK: Reduce Motion

  @Test func withReduceMotionTheGlassAppearsAtOnceWithNoShapeAndOnlyTheContentFades() throws {
    let rig = try makeRig(.fade)
    rig.panel.toggle()
    #expect(!rig.timeline.events.contains("shape:up"))  // no shape at all
    #expect(rig.panel.phase == .open)  // there is nothing to wait for
    #expect(rig.panel.alphaValue == 1)  // the glass, at full opacity, at once
    #expect(rig.panel.orders.contains("front") && rig.panel.orders.contains("key"))
    // The content fades in through AppKit's animator, whose model value is the final one at once.
    #expect(rig.panel.terminalHost.view.alphaValue == 1)
    expectNoVeil(rig)
    finishRig(rig)
  }

  @Test func withReduceMotionAHideTakesGlassAndTextAwayAtOnce() throws {
    let rig = try makeRig(.fade)
    rig.panel.toggle()
    settle(rig)
    rig.timeline.events.removeAll()

    rig.panel.toggle()  // hides
    #expect(rig.timeline.events == ["panel:out"])  // no shape comes up
    #expect(rig.panel.phase == .hidden)
    #expect(rig.panel.terminalHost.view.alphaValue == 1)  // ready for the next show
    finishRig(rig)
  }
}
