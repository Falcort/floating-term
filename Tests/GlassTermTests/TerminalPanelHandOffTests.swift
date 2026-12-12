import AppKit
import Testing

@testable import GlassTerm

/// The hand-off between the shape and the real panel, both ways, who holds the keyboard at each
/// step, and Reduce Motion's, on the real `TerminalPanel` (a subclass that never reaches the screen)
/// with the kind of animation pinned on any machine and a clock that the test winds by hand. Every
/// order given to a window, every request to make a window key, and every alpha given to the panel's
/// window go into one timeline. The rules (plan #23):
/// - a visible glass is never at an alpha strictly between 0 and 1, on its view or on its window,
///   because that switches the glass off;
/// - the opening shape window may be key while it plays, so that its glass matches the key panel's;
///   it never takes a click, never activates the app, and forwards every key event to the terminal;
///   the closing shape window is never key.
/// Nothing here puts a window on screen. They start a real `/bin/sh` through `prepare`, so they
/// belong to the serialized `TerminalHostTests`.
extension TerminalHostTests {
  private final class Timeline {
    var events: [String] = []
  }

  private struct Rig {
    let panel: UnshownPanel
    let clock: ManualClock
    let timeline: Timeline
  }

  private func roleName(_ window: NSWindow) -> String {
    (window as? PanelAnimator.ShapeWindow)?.role == .opening ? "opening" : "closing"
  }

  private func makeRig(_ kind: AnimationKind) throws -> Rig {
    _ = NSApplication.shared
    _ = try #require(NSScreen.main, "the panel needs a screen to place itself on")
    let clock = ManualClock()
    let timeline = Timeline()
    let animator = PanelAnimator(
      schedule: { delay, action in clock.schedule(delay, action) },
      order: { window, front in
        timeline.events.append("\(self.roleName(window)):\(front ? "up" : "out")")
      },
      makeKey: { window in timeline.events.append("\(self.roleName(window)):key") })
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
    for role in [PanelAnimator.Role.opening, .closing] {
      let window = rig.panel.shapeAnimator.makeWindow(role: role)
      #expect(window.alphaValue == 1)
    }
    #expect(rig.panel.shapeAnimator.shapeWindow?.alphaValue == 1)
    #expect(rig.panel.shapeAnimator.glass.alphaValue == 1)
  }

  /// Who holds the keyboard at the end of the timeline: the last window made key, unless it has
  /// been ordered out since. `nil` is none of GlassTerm's windows.
  private func keyHolder(_ events: [String]) -> String? {
    var holder: String?
    for event in events {
      if event == "opening:key" { holder = "opening" }
      if event == "panel:key" { holder = "panel" }
      if event == "opening:out" && holder == "opening" { holder = nil }
      if event == "panel:out" && holder == "panel" { holder = nil }
    }
    return holder
  }

  // MARK: Showing, with a shape

  @Test func aShapeKindPlaysAShapeOnAnyMachine() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.timeline.events.contains("opening:up"))
      finishRig(rig)
    }
  }

  @Test func onShowThePanelIsUpAtAlphaZeroAndNotKeyWhileTheOpeningShapeHoldsTheKeyboard() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.panel.alphaValue == 0)
      #expect(rig.panel.terminalHost.view.alphaValue == 0)
      #expect(rig.panel.orders.contains("front"))
      #expect(!rig.panel.orders.contains("key"))  // the panel is not key...
      let events = rig.timeline.events
      let up = try #require(events.firstIndex(of: "opening:up"))
      let key = try #require(events.firstIndex(of: "opening:key"))
      #expect(up < key)  // ...the opening shape goes up and then takes the keyboard
      #expect(keyHolder(events) == "opening")
      #expect(!events.contains("closing:key"))
      finishRig(rig)
    }
  }

  @Test func onShowThePanelTakesOverAtFullAlphaAndKeyThenTheOpeningShapeGoesInTheSameTurn() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      rig.timeline.events.removeAll()

      rig.clock.fire(0)  // the shape arrives: the hand-off runs
      // The panel's window goes to 1, it becomes key with the terminal as first responder, then
      // the opening shape window is taken away, with nothing in between: one commit, so no frame
      // shows the shape and the panel at full strength together, and none shows neither.
      #expect(rig.timeline.events == ["panel:alpha=1.0", "panel:key", "opening:out"])
      #expect(keyHolder(rig.timeline.events) == "panel")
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

  @Test func onHideTheClosingShapeIsUpBeforeThePanelOrdersOutAndNothingIsBetweenThem() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      settle(rig)
      #expect(rig.panel.phase == .open)
      rig.timeline.events.removeAll()

      rig.panel.toggle()  // hides
      #expect(rig.timeline.events == ["closing:up", "panel:out"])
      #expect(rig.panel.orders.last == "out")  // the panel still goes at once: the keyboard is back
      #expect(keyHolder(rig.timeline.events) == nil)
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
      rig.panel.toggle()  // hides: the closing shape starts where the panel is
      let glass = rig.panel.shapeAnimator.glass
      #expect(rig.panel.shapeAnimator.role == .closing)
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

  @Test func theClosingShapeIsNeverKeyWhateverHappens() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      rig.panel.toggle()  // a reverse during the opening
      settle(rig)
      rig.panel.toggle()  // opens again
      settle(rig)
      rig.panel.toggle()  // hides after it is open
      settle(rig)
      #expect(!rig.timeline.events.contains("closing:key"))
      #expect(!rig.panel.shapeAnimator.makeWindow(role: .closing).canBecomeKey)
      finishRig(rig)
    }
  }

  // MARK: Every way out of the opening leaves one key window, or none once hidden

  @Test func aReverseDuringTheOpeningPutsTheClosingShapeUpAtTheCurrentTAndLeavesNoKeyWindow() throws
  {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()  // shows: the opening shape holds the keyboard
      let animator = rig.panel.shapeAnimator
      animator.apply(t: 0.4)
      rig.timeline.events.removeAll()

      rig.panel.toggle()  // Cmd+` again
      #expect(rig.panel.phase == .closing)
      #expect(rig.timeline.events == ["closing:up", "opening:out", "panel:out"])
      #expect(keyHolder(["opening:key"] + rig.timeline.events) == nil)  // the keyboard goes back
      #expect(animator.progress == 0.4)  // from where it was, with no jump
      finishRig(rig)
    }
  }

  @Test func aShowThatStartsFromAClosingPutsTheOpeningShapeUpAtTheCurrentTAndKey() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      let animator = rig.panel.shapeAnimator
      animator.apply(t: 0.4)
      rig.panel.toggle()  // closing, at 0.4
      rig.timeline.events.removeAll()

      rig.panel.toggle()  // opens again from the closing
      #expect(rig.panel.phase == .opening)
      #expect(rig.timeline.events.contains("opening:up"))
      let up = try #require(rig.timeline.events.firstIndex(of: "opening:up"))
      let key = try #require(rig.timeline.events.firstIndex(of: "opening:key"))
      #expect(up < key)
      #expect(rig.timeline.events.contains("closing:out"))  // the closing shape goes
      #expect(animator.progress == 0.4)  // no jump
      #expect(!rig.timeline.events.contains("closing:key"))
      #expect(keyHolder(rig.timeline.events) == "opening")
      finishRig(rig)
    }
  }

  @Test func theWatchdogFinishingTheOpeningHandsTheKeyboardToThePanelAndItsResignNeverHides() throws
  {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      let opening = rig.panel.shapeAnimator.openingWindow
      // As AppKit does when the panel becomes key: the opening shape resigns.
      rig.panel.onMakeKey = { opening.resignKey() }

      rig.clock.fire(0)  // no display-link frame came: the watchdog ends the opening
      #expect(keyHolder(rig.timeline.events) == "panel")
      #expect(rig.panel.phase == .opening)  // not hidden by the hand-off's own resign
      #expect(!rig.panel.orders.contains("out"))
      settle(rig)
      #expect(rig.panel.phase == .open)
      #expect(keyHolder(rig.timeline.events) == "panel")
      finishRig(rig)
    }
  }

  @Test func aDisplayChangeDuringTheOpeningHandsTheKeyboardToThePanelToo() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      let opening = rig.panel.shapeAnimator.openingWindow
      rig.panel.onMakeKey = { opening.resignKey() }
      #expect(keyHolder(rig.timeline.events) == "opening")

      rig.panel.screensChanged()  // a Dock toggle during the opening: it is finished at once
      #expect(rig.panel.phase == .open)  // and the resign did not hide it
      #expect(keyHolder(rig.timeline.events) == "panel")
      #expect(rig.panel.alphaValue == 1)
      #expect(rig.panel.terminalHost.view.alphaValue == 1)
      #expect(!rig.timeline.events.contains("closing:up"))

      rig.panel.screensChanged()  // and one more once it is open: it is only re-placed
      #expect(keyHolder(rig.timeline.events) == "panel")
      #expect(rig.panel.phase == .open)
      settle(rig)
      expectNoVeil(rig)
      finishRig(rig)
    }
  }

  @Test func aHideAfterTheOpeningLeavesNoKeyWindowOfGlassTerm() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      settle(rig)
      #expect(keyHolder(rig.timeline.events) == "panel")
      rig.panel.toggle()
      #expect(keyHolder(rig.timeline.events) == nil)
      settle(rig)
      #expect(rig.panel.phase == .hidden)
      #expect(keyHolder(rig.timeline.events) == nil)
      finishRig(rig)
    }
  }

  @Test func withReduceMotionThePanelIsKeyAtOnceWithNoShape() throws {
    let rig = try makeRig(.fade)
    rig.panel.toggle()
    #expect(!rig.timeline.events.contains("opening:up"))
    #expect(!rig.timeline.events.contains("opening:key"))
    #expect(keyHolder(rig.timeline.events) == "panel")
    rig.panel.toggle()
    #expect(keyHolder(rig.timeline.events) == nil)
    finishRig(rig)
  }

  // MARK: Focus loss during the play

  @Test func theOpeningShapeResigningKeyDuringThePlayHidesThePanel() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      #expect(rig.panel.phase == .opening)
      rig.timeline.events.removeAll()

      // Another window took the keyboard (a click in another app, Cmd+Tab).
      rig.panel.shapeAnimator.openingWindow.resignKey()
      #expect(rig.panel.phase == .closing)
      #expect(rig.timeline.events == ["closing:up", "opening:out", "panel:out"])
      finishRig(rig)
    }
  }

  @Test func withTheSettingOffTheOpeningShapeResigningKeyLeavesThePanelUp() throws {
    _ = NSApplication.shared
    _ = try #require(NSScreen.main, "the panel needs a screen to place itself on")
    let clock = ManualClock()
    let animator = PanelAnimator(schedule: { delay, action in clock.schedule(delay, action) })
    let panel = UnshownPanel(
      shellPath: "/bin/sh", shapeAnimator: animator, hidesOnFocusLoss: false)
    panel.pinned = .morph
    panel.toggle()
    animator.openingWindow.resignKey()
    #expect(panel.phase == .opening)
    panel.terminalHost.view.processDelegate = nil
    killShell(of: panel.terminalHost)
  }

  // MARK: Forwarding the keys of the opening shape

  private func keyEvent(
    _ characters: String, type: NSEvent.EventType = .keyDown, flags: NSEvent.ModifierFlags = []
  ) -> NSEvent {
    NSEvent.keyEvent(
      with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
      context: nil, characters: characters, charactersIgnoringModifiers: characters,
      isARepeat: false, keyCode: 0)!
  }

  /// What the events typed, `""` for a modifier change (which has no characters).
  private func characters(_ events: [NSEvent]) -> [String] {
    events.map { $0.type == .flagsChanged ? "" : ($0.characters ?? "") }
  }

  @Test func everyKeyEventOfTheOpeningShapeGoesToThePanelsSendEventInOrder() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      let opening = rig.panel.shapeAnimator.openingWindow
      opening.sendEvent(keyEvent("l"))
      opening.sendEvent(keyEvent("l", type: .keyUp))
      opening.sendEvent(keyEvent("", type: .flagsChanged, flags: .option))
      opening.sendEvent(keyEvent("s"))
      #expect(rig.panel.sentEvents.map(\.type) == [.keyDown, .keyUp, .flagsChanged, .keyDown])
      #expect(characters(rig.panel.sentEvents) == ["l", "l", "", "s"])
      finishRig(rig)
    }
  }

  @Test func aKeyEquivalentOfTheOpeningShapeGoesToThePanelsPerformKeyEquivalent() throws {
    let rig = try makeRig(.morph)
    rig.panel.toggle()
    let paste = keyEvent("v", flags: .command)
    let handled = rig.panel.shapeAnimator.openingWindow.performKeyEquivalent(with: paste)
    #expect(handled)
    #expect(rig.panel.keyEquivalents.count == 1)
    #expect(characters(rig.panel.keyEquivalents) == ["v"])
    finishRig(rig)
  }

  @Test func aSequenceThatStraddlesTheHandOffArrivesInOrderWithNothingLostOrDoubled() throws {
    for kind in shapeKinds {
      let rig = try makeRig(kind)
      rig.panel.toggle()
      let opening = rig.panel.shapeAnimator.openingWindow
      opening.sendEvent(keyEvent("a"))  // while the shape plays: the opening shape is key
      opening.sendEvent(keyEvent("b"))

      rig.clock.fire(0)  // the hand-off: the panel takes the keyboard
      #expect(keyHolder(rig.timeline.events) == "panel")
      // From now on AppKit sends the keys to the key window, the panel; one that was already on its
      // way to the opening shape still arrives there, and is forwarded once.
      rig.panel.sendEvent(keyEvent("c"))
      opening.sendEvent(keyEvent("d"))
      rig.panel.sendEvent(keyEvent("e"))

      #expect(characters(rig.panel.sentEvents) == ["a", "b", "c", "d", "e"])
      finishRig(rig)
    }
  }

  @Test func theOpeningShapeNeverHandlesAKeyItselfAndForwardsEscapeToo() throws {
    let rig = try makeRig(.morph)
    rig.panel.toggle()
    rig.panel.shapeAnimator.openingWindow.sendEvent(keyEvent("\u{1B}"))  // Escape
    #expect(characters(rig.panel.sentEvents) == ["\u{1B}"])
    #expect(rig.panel.phase == .opening)  // and Escape never hides
    finishRig(rig)
  }

  // MARK: A press during the text's fade

  /// After the shape has gone, the text still fades in for `Config.fallbackAnimationDuration` and the
  /// phase is still `.opening`. A press then must close like any other hide: the closing shape up
  /// at `t = 1` on the panel's frame before the panel orders out, then a play from 1 to 0.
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
      // The shape up, then the panel out.
      #expect(rig.timeline.events == ["closing:up", "panel:out"])
      #expect(animator.progress == 1)  // the play starts at t = 1...
      #expect(rig.clock.pending.count == pending + 1)  // ...with its own watchdog
      let glass = animator.glass
      let screen = try #require(rig.panel.screen ?? NSScreen.main)
      let expected = rig.panel.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
      #expect(abs(glass.frame.width - expected.width) <= 1)
      #expect(glass.alphaValue == 1)

      settle(rig)  // the older settle does nothing, the play's watchdog ends it
      #expect(rig.panel.phase == .hidden)
      #expect(rig.timeline.events.last == "closing:out")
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
    #expect(!rig.timeline.events.contains("opening:up"))  // no shape at all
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
