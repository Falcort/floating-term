import AppKit
import Testing

@testable import GlassTerm

/// The pure decisions of the animation, and the shape window, which is built and drawn but never
/// shown: nothing appears on screen.
@MainActor
struct PanelAnimatorTests {
  // The MacBook Pro's display (1512 x 993 pt): the camera cutout is 59 pt wide and 40 pt high.
  private let screen = NSRect(x: 0, y: 0, width: 1512, height: 993)
  private let left = NSRect(x: 0, y: 953, width: 726.5, height: 40)
  private let right = NSRect(x: 785.5, y: 953, width: 726.5, height: 40)
  private let panel = NSRect(x: 8, y: 8, width: 588.8, height: 932)

  // MARK: Cutout

  @Test func theCutoutIsTheGapBetweenTheTwoAreas() {
    let cutout = PanelAnimator.cutoutRect(
      auxiliaryTopLeft: left, auxiliaryTopRight: right, screenFrame: screen)
    #expect(cutout == NSRect(x: 726.5, y: 953, width: 59, height: 40))
  }

  @Test func withoutBothAreasThereIsNoCutout() {
    #expect(
      PanelAnimator.cutoutRect(auxiliaryTopLeft: nil, auxiliaryTopRight: nil, screenFrame: screen)
        == nil)
    #expect(
      PanelAnimator.cutoutRect(auxiliaryTopLeft: left, auxiliaryTopRight: nil, screenFrame: screen)
        == nil)
    #expect(
      PanelAnimator.cutoutRect(auxiliaryTopLeft: nil, auxiliaryTopRight: right, screenFrame: screen)
        == nil)
  }

  @Test func areasInTheScreensOwnCoordinatesAreMovedToItsFrame() {
    // A display placed to the right of another starts at x = 1512. If the areas came in its own
    // coordinates (from 0), the cutout would be off by that origin.
    let frame = NSRect(x: 1512, y: 0, width: 1512, height: 993)
    let local = PanelAnimator.cutoutRect(
      auxiliaryTopLeft: left, auxiliaryTopRight: right, screenFrame: frame)
    #expect(local == NSRect(x: 1512 + 726.5, y: 953, width: 59, height: 40))
    // The same areas in the global coordinates of that screen need no move.
    let globalLeft = left.offsetBy(dx: 1512, dy: 0)
    let globalRight = right.offsetBy(dx: 1512, dy: 0)
    let global = PanelAnimator.cutoutRect(
      auxiliaryTopLeft: globalLeft, auxiliaryTopRight: globalRight, screenFrame: frame)
    #expect(global == local)
    // On a screen at the origin both readings are the same.
    #expect(
      PanelAnimator.cutoutRect(
        auxiliaryTopLeft: left, auxiliaryTopRight: right, screenFrame: screen)
        == NSRect(x: 726.5, y: 953, width: 59, height: 40))
  }

  @Test func areasThatLeaveNoGapAreNoCutout() {
    let touching = NSRect(x: 726.5, y: 953, width: 785.5, height: 40)
    #expect(
      PanelAnimator.cutoutRect(
        auxiliaryTopLeft: left, auxiliaryTopRight: touching, screenFrame: screen) == nil)
    let overlapping = NSRect(x: 700, y: 953, width: 812, height: 40)
    #expect(
      PanelAnimator.cutoutRect(
        auxiliaryTopLeft: left, auxiliaryTopRight: overlapping, screenFrame: screen) == nil)
  }

  @Test func areasWithNoHeightAreNoCutout() {
    let flatLeft = NSRect(x: 0, y: 993, width: 726.5, height: 0)
    let flatRight = NSRect(x: 785.5, y: 993, width: 726.5, height: 0)
    #expect(
      PanelAnimator.cutoutRect(
        auxiliaryTopLeft: flatLeft, auxiliaryTopRight: flatRight, screenFrame: screen) == nil)
  }

  // MARK: Which animation

  private let cutout = NSRect(x: 726.5, y: 953, width: 59, height: 40)

  private func kind(
    cutout: NSRect? = NSRect(x: 726.5, y: 953, width: 59, height: 40), reduceMotion: Bool = false,
    camera: Bool = true, duration: Double = 0.35, fallback: Double = 0.15
  ) -> AnimationKind {
    PanelAnimator.animationKind(
      cutout: cutout, reduceMotion: reduceMotion, cameraEnabled: camera, duration: duration,
      fallbackDuration: fallback)
  }

  @Test func aCutoutMorphs() {
    #expect(kind() == .morph)
  }

  @Test func noCutoutSlidesAndFades() {
    #expect(kind(cutout: nil) == .slide)
  }

  @Test func theCameraSwitchOffUsesTheFallbackEvenWithACutout() {
    #expect(kind(camera: false) == .slide)
  }

  @Test func reduceMotionFadesEvenWithACutout() {
    #expect(kind(reduceMotion: true) == .fade)
    #expect(kind(cutout: nil, reduceMotion: true) == .fade)
  }

  @Test func aDurationOfZeroMeansNoAnimation() {
    #expect(kind(duration: 0) == .none)  // the camera morph switched off
    #expect(kind(cutout: nil, fallback: 0) == .none)
    #expect(kind(reduceMotion: true, fallback: 0) == .none)
    #expect(kind(camera: false, fallback: 0) == .none)
  }

  @Test func theFallbackDurationDoesNotChangeTheMorph() {
    #expect(kind(fallback: 0) == .morph)
  }

  // MARK: The shape's track

  /// What macOS 27 reads from the panel with the Dock hidden: the bottom-left corner, by the
  /// rounded display corner, is the larger one.
  private let radii = CornerRadii(topLeft: 16, topRight: 16, bottomLeft: 27.13, bottomRight: 16)

  // The camera end of the morph: a shape of no size at the cutout's centre (756, 973).
  private let cameraPoint = NSRect(x: 756, y: 973, width: 0, height: 0)

  private func track(_ kind: AnimationKind) -> ShapeTrack? {
    PanelAnimator.track(
      kind: kind, cutout: cutout, panelFrame: panel, panelCornerRadii: radii, screenFrame: screen)
  }

  @Test func theMorphStartsAsAShapeOfNoSizeAtTheCutoutsCentreAndEndsAsThePanelsGlass() throws {
    let morph = try #require(track(.morph))
    #expect(morph.start.rect == cameraPoint)
    #expect(morph.start.rect.midX == cutout.midX)
    #expect(morph.start.rect.midY == cutout.midY)
    #expect(morph.start.cornerRadii == CornerRadii(0))
    #expect(morph.end.rect == panel)
    #expect(morph.end.cornerRadii == radii)
  }

  @Test func theCameraPointIsTheCutoutsCentreWhateverItsSize() {
    for zone in [
      cutout, NSRect(x: 100.5, y: 20, width: 33, height: 7),
      NSRect(x: -5, y: 3, width: 1, height: 1),
    ] {
      let point = PanelAnimator.cameraPoint(in: zone)
      #expect(point.size == .zero)
      #expect(point.midX == zone.midX && point.midY == zone.midY)
    }
  }

  /// An alpha below 1 on the glass or on its window switches the glass off (plan #23, measured on
  /// screen), so the rule is that a visible glass is never strictly between 0 and 1, on its view or
  /// on its window. The shape's glass and its window are at 1 at every `t` of every shape.
  @Test func theGlassAndItsWindowAreAtFullOpacityAtEveryTOfEveryShape() throws {
    _ = NSApplication.shared
    for kind in [AnimationKind.morph, .slide] {
      let animator = PanelAnimator()
      animator.configure(track: try #require(track(kind)), screenFrame: screen)
      for step in -10...130 {  // a spring can overshoot both ways
        animator.apply(t: Double(step) / 100)
        #expect(animator.glass.alphaValue == 1)
        #expect(animator.shapeWindow?.alphaValue == 1)
      }
    }
  }

  @Test func theShapeIsNothingAtTheCameraAndStaysInsideTheCutoutNearIt() throws {
    let morph = try #require(track(.morph))
    // Invisible at t = 0: no size, at the cutout's centre.
    #expect(morph.state(at: 0).rect.size == .zero)
    #expect(morph.state(at: 0).rect.midX == cutout.midX)
    // Near the camera the shape is tiny and stays inside the reserved zone around the camera, for
    // the first fiftieth of the track: nothing shows beside or above that zone.
    for t in [CGFloat(0), 0.005, 0.01, 0.02] {
      #expect(cutout.contains(morph.state(at: t).rect))
    }
    // And it grows from there: bigger at every step.
    var previous = morph.state(at: 0).rect.width
    for step in 1...50 {
      let width = morph.state(at: CGFloat(step) / 100).rect.width
      #expect(width > previous)
      previous = width
    }
  }

  @Test func theSameTAlwaysDrawsTheSameShapeWhicheverWayItIsReached() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    animator.configure(track: try #require(track(.morph)), screenFrame: screen)
    func drawn(_ t: Double) -> [CGFloat] {
      animator.apply(t: t)
      return [animator.glass.alphaValue, animator.glass.frame.minX, animator.glass.frame.width]
    }
    // An opening reaches 0.1 from below, a closing from above, and a reverse started partway
    // (the shape was at 0.6, a press turned it around) from wherever it was.
    let up = drawn(0.1)
    _ = drawn(0.6)
    let down = drawn(0.1)
    _ = drawn(0)
    let fromTheCamera = drawn(0.1)
    #expect(up == down)
    #expect(up == fromTheCamera)
    #expect(up[0] == 1)  // glass, at full opacity, the whole way
  }

  @Test func theTrackIsExactAtItsEnds() throws {
    for kind in [AnimationKind.morph, .slide] {
      let track = try #require(track(kind))
      #expect(track.state(at: 0) == track.start)
      #expect(track.state(at: 1) == track.end)
    }
  }

  @Test func everyValueOfTheMorphIsMonotonicBetweenItsEnds() throws {
    let morph = try #require(track(.morph))
    var previous = morph.state(at: 0)
    for step in 1...100 {
      let state = morph.state(at: CGFloat(step) / 100)
      #expect(state.rect.width >= previous.rect.width)
      #expect(state.rect.height >= previous.rect.height)
      #expect(state.rect.minX <= previous.rect.minX)  // the shape grows to the left...
      #expect(state.rect.minY <= previous.rect.minY)  // ...and down, towards the panel
      #expect(state.cornerRadii.topLeft >= previous.cornerRadii.topLeft)  // 0 up to 16
      #expect(state.cornerRadii.topRight >= previous.cornerRadii.topRight)
      #expect(state.cornerRadii.bottomLeft >= previous.cornerRadii.bottomLeft)  // 0 up to 27.13
      #expect(state.cornerRadii.bottomRight >= previous.cornerRadii.bottomRight)
      previous = state
    }
  }

  @Test func aSpringOvershootKeepsTheRadiiInRange() throws {
    let morph = try #require(track(.morph))
    let past = morph.state(at: 1.1)
    #expect(past.cornerRadii.topLeft >= 0 && past.cornerRadii.bottomRight >= 0)
    let before = morph.state(at: -0.1)
    #expect(before.cornerRadii.topLeft >= 0 && before.cornerRadii.bottomLeft >= 0)
  }

  @Test func theSlideStartsJustOffTheLeftEdgeOfTheScreen() throws {
    let slide = try #require(track(.slide))
    #expect(slide.start.rect.maxX == screen.minX)
    #expect(slide.start.rect.minY == panel.minY)
    #expect(slide.start.rect.size == panel.size)
    #expect(slide.start.cornerRadii == radii)
    #expect(slide.end.rect == panel)
  }

  @Test func theSlideMovesByPositionOnly() throws {
    let slide = try #require(track(.slide))
    #expect(slide.start.rect.size == slide.end.rect.size)
    #expect(slide.start.cornerRadii == slide.end.cornerRadii)
    #expect(slide.start.rect.minY == slide.end.rect.minY)
    var previous = slide.state(at: 0).rect.minX
    for step in 1...100 {
      let x = slide.state(at: CGFloat(step) / 100).rect.minX
      #expect(x > previous)  // in from the left, never back
      previous = x
    }
  }

  @Test func reduceMotionAndNoAnimationHaveNoShape() {
    #expect(track(.fade) == nil)  // the glass appears at once
    #expect(track(.none) == nil)
  }

  @Test func aMorphNeedsACutout() {
    #expect(
      PanelAnimator.track(
        kind: .morph, cutout: nil, panelFrame: panel, panelCornerRadii: radii, screenFrame: screen)
        == nil)
  }

  // MARK: Corners

  @Test func theLargestRadiusIsTheLargestOfTheFour() {
    #expect(radii.largest == 27.13)
    #expect(CornerRadii(16).largest == 16)
  }

  // MARK: The spring

  @Test func theSpringIsExactAtItsEnds() {
    #expect(Spring.progress(0) == 0)
    #expect(Spring.progress(-1) == 0)
    #expect(Spring.progress(1) == 1)
    #expect(Spring.progress(2) == 1)
  }

  @Test func theSpringStartsFastOvershootsLittleAndIsAtRestAtTheEnd() {
    #expect(Spring.progress(0.1) > 0.1)  // quicker than a straight line
    var peak = 0.0
    for step in 0...100 { peak = max(peak, Spring.progress(Double(step) / 100)) }
    #expect(peak > 1)  // it is a spring
    #expect(peak < 1.03)  // a small overshoot
    #expect(abs(Spring.progress(0.99) - 1) < 0.005)  // no jump at the end
  }

  @Test func theMotionIsSpreadOverTheDurationSoThatTheEyeSeesIt() {
    // A spring that covers the whole way in the first fifth of the duration is over in about
    // 70 ms at 0.35 s: it reads as a blink. Half the way takes at least a tenth of the duration
    // and the first fifth does not complete it.
    #expect(Spring.progress(0.1) < 0.5)
    #expect(Spring.progress(0.2) < 0.7)
    #expect(Spring.progress(0.5) > 0.9)  // and it is nearly there by the middle
  }

  // MARK: Pressing Cmd+` during an animation

  @Test func aPressOpensWhatIsHiddenOrClosingAndClosesWhatIsOpenOrOpening() {
    #expect(PanelPhase.hidden.afterPress == .opening)
    #expect(PanelPhase.closing.afterPress == .opening)
    #expect(PanelPhase.open.afterPress == .closing)
    #expect(PanelPhase.opening.afterPress == .closing)
  }

  @Test func theEndOfAnAnimationSettlesThePhase() {
    #expect(PanelPhase.opening.afterAnimation == .open)
    #expect(PanelPhase.closing.afterAnimation == .hidden)
    #expect(PanelPhase.open.afterAnimation == .open)
    #expect(PanelPhase.hidden.afterAnimation == .hidden)
  }

  @Test func manyQuickPressesEndShownOrHiddenAsTheLastOneAsks() {
    // Whatever the number of presses, then the animation that ends, the phase is settled.
    for presses in 1...9 {
      var phase = PanelPhase.hidden
      for _ in 1...presses { phase = phase.afterPress }
      phase = phase.afterAnimation
      #expect(phase == (presses % 2 == 1 ? .open : .hidden))
    }
  }

  // MARK: The shape window (never shown)

  @Test func theShapeWindowIsClickThroughNeverKeyAndAboveTheMenuBar() {
    _ = NSApplication.shared
    let window = PanelAnimator().makeWindow()
    #expect(window.ignoresMouseEvents)
    #expect(!window.canBecomeKey)  // the closing shape: never key
    #expect(!window.canBecomeMain)
    let opening = PanelAnimator().makeWindow(role: .opening)
    #expect(opening.canBecomeKey)  // the opening shape may be key while it plays
    #expect(!opening.canBecomeMain)
    #expect(opening.ignoresMouseEvents)  // and never takes a click
    #expect(opening.styleMask.contains(.nonactivatingPanel))  // nor activates the app
    #expect(opening.animationBehavior == NSWindow.AnimationBehavior.none)
    #expect(window.styleMask.contains(.borderless))
    #expect(window.styleMask.contains(.nonactivatingPanel))
    #expect(window.level.rawValue > NSWindow.Level.mainMenu.rawValue)
    // Exactly the panel's behaviour across Spaces and full screen, and none of the three
    // exclusive ones (managed, transient, stationary) on top of it.
    #expect(window.collectionBehavior == TerminalPanel.collectionBehavior)
    #expect(!window.collectionBehavior.contains(.stationary))
    #expect(!window.isOpaque)
    #expect(window.hasShadow)  // the panel's own shadow, so that none pops at the hand-off
    // The system fades a window out over about 0.2 s at a window alpha below 1 unless told not to.
    #expect(window.animationBehavior == NSWindow.AnimationBehavior.none)
    #expect(!window.isVisible)
  }

  @Test func theShapeWindowCanBeBuiltAheadWithoutShowingIt() {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    #expect(animator.shapeWindow == nil)
    animator.warmUp()
    #expect(animator.shapeWindow != nil)
    #expect(animator.shapeWindow?.isVisible == false)
    let window = animator.shapeWindow
    animator.warmUp()
    #expect(animator.shapeWindow === window)  // built once
  }

  /// By default macOS fades a window out over about 0.2 s (measured: still in the on-screen list for
  /// 220 ms after `orderOut`, its alpha falling to 0) at a window alpha below 1, which switches the
  /// glass off. At the hand-off the shape window then spends that time over the panel's glass as a
  /// veil: the blink. A hide that comes within the fade finds the shape window still fading.
  @Test func neitherThePanelNorTheShapeWindowIsAnimatedByTheSystem() {
    _ = NSApplication.shared
    let panel = TerminalPanel()
    #expect(panel.animationBehavior == NSWindow.AnimationBehavior.none)
    #expect(panel.shapeAnimator.shapeWindow?.animationBehavior == NSWindow.AnimationBehavior.none)
    #expect(panel.shapeAnimator.makeWindow().animationBehavior == NSWindow.AnimationBehavior.none)
  }

  @Test func thePanelAndTheShapeWindowShareTheirSpacesBehaviour() {
    _ = NSApplication.shared
    let panel = TerminalPanel()
    #expect(panel.collectionBehavior == TerminalPanel.collectionBehavior)
    #expect(panel.shapeAnimator.shapeWindow?.collectionBehavior == panel.collectionBehavior)
    #expect(panel.shapeAnimator.shapeWindow?.isVisible == false)
  }

  @Test func theShapeIsARealGlassViewAndNothingElse() {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    for role in [PanelAnimator.Role.opening, .closing] {
      let window = animator.makeWindow(role: role)
      let views = window.contentView?.subviews ?? []
      #expect(views.count == 1)  // no black one under it
      #expect(views.first === window.glass)
      #expect(window.glass.style == Config.glassStyle)  // an NSGlassEffectView, by its type
    }
  }

  @Test func drawingTheShapeFollowsTheTrackInTheScreensCoordinates() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    let track = try #require(track(.morph))
    animator.configure(track: track, screenFrame: screen)
    #expect(animator.shapeWindow?.isVisible == false)  // configured, not shown

    // At the camera: no size, at the cutout's centre, and the glass at full opacity all the same.
    animator.apply(t: 0)
    #expect(animator.glass.frame == cameraPoint)
    #expect(animator.glass.radii == CornerRadii(0))
    #expect(animator.glass.alphaValue == 1)

    // In between: the shape grows, and its glass stays at full opacity.
    for t in [0.05, 0.25, 0.5, 0.75] {
      animator.apply(t: t)
      #expect(animator.glass.alphaValue == 1)
      #expect(animator.glass.frame == track.state(at: CGFloat(t)).rect)
    }

    animator.apply(t: 1)
    #expect(animator.glass.frame == panel)
    #expect(animator.glass.radii == radii)
    #expect(animator.glass.alphaValue == 1)
    #expect(animator.progress == 1)
  }

  @Test
  func theShapeWindowCoversTheScreenExactlyAndTheShapeStartsAtTheCutoutsCentreInItsCoordinates()
    throws
  {
    _ = NSApplication.shared
    // The built-in display, and others placed to the left, to the right and below it, as with an
    // external display.
    for origin in [CGPoint(x: 0, y: 0), CGPoint(x: -1512, y: 0), CGPoint(x: 1512, y: -200)] {
      let animator = PanelAnimator()
      let screenThere = NSRect(origin: origin, size: screen.size)
      let cutoutThere = cutout.offsetBy(dx: origin.x, dy: origin.y)
      let panelThere = panel.offsetBy(dx: origin.x, dy: origin.y)
      let track = try #require(
        PanelAnimator.track(
          kind: .morph, cutout: cutoutThere, panelFrame: panelThere, panelCornerRadii: radii,
          screenFrame: screenThere))
      animator.configure(track: track, screenFrame: screenThere)

      // The helper's own frame is the screen's: a window frame, so whole points only.
      #expect(animator.shapeWindow?.frame == screenThere)

      // At t = 0 the shape is at the cutout's centre, in the helper's coordinates: the point minus
      // the screen's origin.
      animator.apply(t: 0)
      #expect(animator.glass.frame == cameraPoint)

      animator.apply(t: 1)
      #expect(animator.glass.frame == panel)
    }
  }

  @Test func theShapeNeverGoesPastTheCameraOnTheWayBackIntoIt() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    let track = try #require(track(.morph))
    animator.configure(track: track, screenFrame: screen)
    // A spring running backwards overshoots to a negative t: the shape must stay at the camera
    // and not swing out beside it (a negative size would), and it stays glass.
    animator.apply(t: -0.03)
    #expect(animator.glass.frame == cameraPoint)
    #expect(animator.glass.alphaValue == 1)
    #expect(animator.progress == 0)
    // The other end may go a little past the panel.
    animator.apply(t: 1.02)
    #expect(animator.glass.frame.width > panel.width)
  }

  @Test func onAScreenNotAtTheOriginTheShapeIsDrawnRelativeToTheScreen() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    let offset = NSRect(x: 1512, y: 0, width: 1920, height: 1080)
    let panelThere = NSRect(x: 1520, y: 8, width: 700, height: 1000)
    let track = try #require(
      PanelAnimator.track(
        kind: .slide, cutout: nil, panelFrame: panelThere, panelCornerRadii: CornerRadii(16),
        screenFrame: offset)
    )
    animator.configure(track: track, screenFrame: offset)
    animator.apply(t: 1)
    #expect(animator.glass.frame == NSRect(x: 8, y: 8, width: 700, height: 1000))
  }

  // MARK: The watchdog

  /// An animator on a manual clock, its shape window prepared but never shown. In a test no frame
  /// ever comes from a display link, which is the case the watchdog is for.
  private func animatorOnAManualClock() throws -> (PanelAnimator, ManualClock) {
    _ = NSApplication.shared
    let clock = ManualClock()
    let animator = PanelAnimator(schedule: { delay, action in clock.schedule(delay, action) })
    animator.configure(track: try #require(track(.morph)), screenFrame: screen)
    return (animator, clock)
  }

  @Test func whenNoFrameComesTheWatchdogFinishesTheAnimationByHand() throws {
    let (animator, clock) = try animatorOnAManualClock()
    var finished = 0
    animator.begin(from: 0, to: 1, duration: 0.35) { finished += 1 }

    // One watchdog, set for the duration and the margin.
    #expect(clock.pending.count == 1)
    #expect(abs(clock.pending[0].delay - (0.35 + Config.animationWatchdogMargin)) < 1e-9)
    #expect(finished == 0)

    clock.fire(0)
    #expect(finished == 1)  // handed over
    #expect(animator.progress == 1)  // the shape at its last state
    #expect(animator.glass.frame == panel)
  }

  @Test func theWatchdogOfAPartialPlayWaitsForThePartOfTheDurationThatPlays() throws {
    let (animator, clock) = try animatorOnAManualClock()
    animator.begin(from: 0.6, to: 0, duration: 0.35) {}  // a hide that starts at 60 %
    #expect(abs(clock.pending[0].delay - (0.35 * 0.6 + Config.animationWatchdogMargin)) < 1e-9)
  }

  @Test func theWatchdogDoesNothingOnceTheAnimationHasFinished() throws {
    let (animator, clock) = try animatorOnAManualClock()
    var finished = 0
    animator.begin(from: 1, to: 0, duration: 0.35) { finished += 1 }
    animator.finish()  // a normal end, from the last frame
    #expect(finished == 1)

    clock.fire(0)  // the watchdog comes late: nothing more happens
    #expect(finished == 1)
  }

  @Test func aNewerAnimationMakesAnOlderWatchdogDoNothing() throws {
    let (animator, clock) = try animatorOnAManualClock()
    var older = 0
    var newer = 0
    animator.begin(from: 0, to: 1, duration: 0.35) { older += 1 }
    animator.begin(from: 1, to: 0, duration: 0.35) { newer += 1 }  // a press turned it around
    #expect(clock.pending.count == 2)

    clock.fire(0)  // the older watchdog: the newer play is the one running
    #expect(older == 0)
    #expect(newer == 0)

    clock.fire(1)
    #expect(newer == 1)
    #expect(older == 0)  // the replaced animation never completes
    #expect(animator.progress == 0)
  }

  @Test func stoppingTheAnimatorMakesTheWatchdogDoNothing() throws {
    let (animator, clock) = try animatorOnAManualClock()
    var finished = 0
    animator.begin(from: 0, to: 1, duration: 0.35) { finished += 1 }
    animator.stop()
    clock.fire(0)
    #expect(finished == 0)
  }
}
