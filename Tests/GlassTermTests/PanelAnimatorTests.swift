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
    #expect(kind(cutout: nil) == .slideFade)
  }

  @Test func theCameraSwitchOffUsesTheFallbackEvenWithACutout() {
    #expect(kind(camera: false) == .slideFade)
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

  // The camera end of the morph, pinned here whatever `Config` says: a 12 x 8 pt capsule that
  // fades in over the first fifth of the way. Centred on the cutout's centre (756, 973).
  private let dotSize = CGSize(width: 12, height: 8)
  private let dot = NSRect(x: 750, y: 969, width: 12, height: 8)
  private let fadePortion: CGFloat = 0.2

  private func track(_ kind: AnimationKind) -> ShapeTrack? {
    PanelAnimator.track(
      kind: kind, cutout: cutout, panelFrame: panel, panelCornerRadii: radii, screenFrame: screen,
      dotSize: dotSize, fadePortion: fadePortion)
  }

  @Test func theMorphStartsAsASmallBlackCapsuleAtTheCutoutsCentreAndEndsAsThePanelsGlass() throws {
    let morph = try #require(track(.morph))
    #expect(morph.start.rect == dot)
    // Not the zone's rect: the camera is a small hole in the middle of it.
    #expect(morph.start.rect.midX == cutout.midX)
    #expect(morph.start.rect.midY == cutout.midY)
    #expect(morph.start.cornerRadii == CornerRadii(dot.height / 2))  // a capsule
    #expect(morph.start.blackOpacity == 1)
    #expect(morph.start.glassOpacity == 0)
    #expect(morph.start.cameraOpacity == 0)  // it fades in
    #expect(morph.end.rect == panel)
    #expect(morph.end.cornerRadii == radii)
    #expect(morph.end.blackOpacity == 0)
    #expect(morph.end.glassOpacity == 1)
    #expect(morph.end.cameraOpacity == 1)
    #expect(morph.fadePortion == fadePortion)
  }

  @Test func theMorphTakesTheCameraEndFromConfigByDefault() throws {
    let morph = try #require(
      PanelAnimator.track(
        kind: .morph, cutout: cutout, panelFrame: panel, panelCornerRadii: radii,
        screenFrame: screen))
    #expect(morph.start.rect == PanelAnimator.cameraDot(in: cutout, size: Config.cameraDotSize))
    #expect(morph.fadePortion == min(max(Config.cameraFadePortion, 0), 1))
    // Whatever the settings, the dot is inside the reserved zone.
    #expect(cutout.contains(morph.start.rect))
  }

  @Test func theDotIsKeptInsideTheCutoutAndNeverNegative() {
    #expect(PanelAnimator.cameraDot(in: cutout, size: CGSize(width: 100, height: 100)) == cutout)
    let none = PanelAnimator.cameraDot(in: cutout, size: CGSize(width: -3, height: -3))
    #expect(none.size == .zero)
    #expect(none.midX == cutout.midX && none.midY == cutout.midY)
    // Half points are kept: an odd width sits half a point off the whole ones.
    let odd = PanelAnimator.cameraDot(in: cutout, size: CGSize(width: 11, height: 8))
    #expect(odd == NSRect(x: 750.5, y: 969, width: 11, height: 8))
  }

  @Test func theShapeFadesInOverTheFirstPartOfTheMorphAndIsOpaqueFromThen() throws {
    let morph = try #require(track(.morph))
    #expect(morph.state(at: 0).cameraOpacity == 0)  // nothing visible at the camera
    #expect(morph.state(at: fadePortion).cameraOpacity == 1)
    #expect(morph.state(at: fadePortion / 2).cameraOpacity == 0.5)
    var previous: CGFloat = 0
    for step in 0...100 {
      let t = CGFloat(step) / 100
      let cameraOpacity = morph.state(at: t).cameraOpacity
      #expect(cameraOpacity >= previous)  // monotonic: the way out of a closing is the way back
      #expect(cameraOpacity == min(1, t / fadePortion))  // a function of t alone
      if t >= fadePortion { #expect(cameraOpacity == 1) }
      previous = cameraOpacity
    }
  }

  @Test func theCameraOpacityStaysWithinZeroAndOneLikeTheOtherAlphas() throws {
    let morph = try #require(track(.morph))
    // A spring's overshoot can ask for a t below 0 or above 1.
    #expect(morph.state(at: -0.3).cameraOpacity == 0)
    #expect(morph.state(at: 1.3).cameraOpacity == 1)
  }

  @Test func theSameTAlwaysDrawsTheSameShapeWhicheverWayItIsReached() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    animator.configure(track: try #require(track(.morph)), screenFrame: screen)
    func drawn(_ t: Double) -> [CGFloat] {
      animator.apply(t: t)
      return [animator.black.alphaValue, animator.glass.alphaValue, animator.black.frame.minX]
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
    // Half faded in, and 0.9 of the black left in the cross-dissolve: a product of two
    // floating-point values, so compared with a tolerance.
    #expect(abs(up[0] - 0.5 * 0.9) < 1e-6)
  }

  @Test func theFadeOfTheMorphIsOffWithAPortionOfZeroAndKeptWithinTheTrack() throws {
    func morph(_ portion: CGFloat) throws -> ShapeTrack {
      try #require(
        PanelAnimator.track(
          kind: .morph, cutout: cutout, panelFrame: panel, panelCornerRadii: radii,
          screenFrame: screen, dotSize: dotSize, fadePortion: portion))
    }
    let off = try morph(0)
    #expect(off.start.cameraOpacity == 1)
    #expect(off.state(at: 0).cameraOpacity == 1)
    // A portion past the whole track would never reach full opacity at the panel.
    let past = try morph(3)
    #expect(past.fadePortion == 1)
    #expect(past.state(at: 1).cameraOpacity == 1)
    // At or below 0 there is no fade at all: the shape is as visible at the camera as anywhere.
    for portion in [CGFloat(-1), -0.0001, 0] {
      let none = try morph(portion)
      #expect(none.fadePortion == 0)
      #expect(none.start.cameraOpacity == 1)
      for t in [CGFloat(-0.2), 0, 0.05, 0.3, 0.7, 1, 1.2] {
        #expect(none.state(at: t).cameraOpacity == 1)
      }
    }
  }

  @Test func theFallbacksDoNotFadeTheWholeShape() throws {
    for kind in [AnimationKind.slideFade, .fade] {
      let track = try #require(track(kind))
      #expect(track.fadePortion == 0)
      #expect(track.state(at: 0).cameraOpacity == 1)
      #expect(track.state(at: 0.5).cameraOpacity == 1)
    }
  }

  @Test func theTrackIsExactAtItsEnds() throws {
    for kind in [AnimationKind.morph, .slideFade, .fade] {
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
      #expect(state.rect.minX <= previous.rect.minX)  // the pill grows to the left...
      #expect(state.rect.minY <= previous.rect.minY)  // ...and down, towards the panel
      #expect(state.cornerRadii.topLeft >= previous.cornerRadii.topLeft)  // 4 up to 16
      #expect(state.cornerRadii.topRight >= previous.cornerRadii.topRight)
      #expect(state.cornerRadii.bottomLeft >= previous.cornerRadii.bottomLeft)  // 4 up to 27.13
      #expect(state.cornerRadii.bottomRight >= previous.cornerRadii.bottomRight)
      #expect(state.blackOpacity <= previous.blackOpacity)
      #expect(state.glassOpacity >= previous.glassOpacity)
      #expect(state.cameraOpacity >= previous.cameraOpacity)
      previous = state
    }
  }

  @Test func aSpringOvershootKeepsTheOpacitiesAndTheRadiusInRange() throws {
    let morph = try #require(track(.morph))
    let past = morph.state(at: 1.1)
    #expect(past.blackOpacity == 0)
    #expect(past.glassOpacity == 1)
    #expect(past.cameraOpacity == 1)
    #expect(past.cornerRadii.topLeft >= 0 && past.cornerRadii.bottomRight >= 0)
    let before = morph.state(at: -0.1)
    #expect(before.blackOpacity == 1)
    #expect(before.glassOpacity == 0)
    #expect(before.cameraOpacity == 0)
  }

  @Test func theSlideStartsJustOffTheLeftEdgeOfTheScreen() throws {
    let slide = try #require(track(.slideFade))
    #expect(slide.start.rect.maxX == screen.minX)
    #expect(slide.start.rect.minY == panel.minY)
    #expect(slide.start.rect.size == panel.size)
    #expect(slide.start.cornerRadii == radii)
    #expect(slide.start.blackOpacity == 0)
    #expect(slide.start.glassOpacity == 0)
    #expect(slide.end.rect == panel)
  }

  @Test func theFadeStaysWhereThePanelIs() throws {
    let fade = try #require(track(.fade))
    #expect(fade.start.rect == panel)
    #expect(fade.end.rect == panel)
    #expect(fade.start.glassOpacity == 0)
    #expect(fade.end.glassOpacity == 1)
  }

  @Test func noAnimationHasNoTrackAndAMorphNeedsACutout() {
    #expect(track(.none) == nil)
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

  @Test func theCornerPathHasTheRectsBoundsAndRoundsEachCorner() {
    let rect = CGRect(x: 0, y: 0, width: 200, height: 100)
    let path = radii.path(in: rect)
    #expect(path.boundingBox == rect)
    #expect(path.contains(CGPoint(x: 100, y: 50)))
    // The bottom-left corner is rounded by 27.13 pt, the top-left one by 16 pt: a point 5 pt in
    // from each corner is outside the first and inside the second... at 16 pt the arc passes
    // 4.7 pt in along the diagonal, so (5, 95) is in, and (5, 5) is out.
    #expect(!path.contains(CGPoint(x: 5, y: 5)))
    #expect(path.contains(CGPoint(x: 5, y: 95)))
  }

  @Test func aRadiusNeverExceedsHalfTheShorterSide() {
    // The cutout pill: 59 x 40 with radii of 20 is a capsule, whose bounds are the rect's.
    let rect = CGRect(x: 0, y: 0, width: 59, height: 40)
    let capsule = CornerRadii(40).path(in: rect)  // asked for more than half: clamped to 20
    #expect(capsule.boundingBox == rect)
    #expect(capsule.contains(CGPoint(x: 29.5, y: 20)))
    #expect(!capsule.contains(CGPoint(x: 1, y: 1)))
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
    #expect(!window.canBecomeKey)
    #expect(!window.canBecomeMain)
    #expect(window.styleMask.contains(.borderless))
    #expect(window.styleMask.contains(.nonactivatingPanel))
    #expect(window.level.rawValue > NSWindow.Level.mainMenu.rawValue)
    // Exactly the panel's behaviour across Spaces and full screen, and none of the three
    // exclusive ones (managed, transient, stationary) on top of it.
    #expect(window.collectionBehavior == TerminalPanel.collectionBehavior)
    #expect(!window.collectionBehavior.contains(.stationary))
    #expect(!window.isOpaque)
    #expect(!window.hasShadow)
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

  @Test func thePanelAndTheShapeWindowShareTheirSpacesBehaviour() {
    _ = NSApplication.shared
    let panel = TerminalPanel()
    #expect(panel.collectionBehavior == TerminalPanel.collectionBehavior)
    #expect(panel.shapeAnimator.shapeWindow?.collectionBehavior == panel.collectionBehavior)
    #expect(panel.shapeAnimator.shapeWindow?.isVisible == false)
  }

  @Test func theShapeIsARealGlassViewOverABlackOne() {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    let window = animator.makeWindow()
    let views = window.contentView?.subviews ?? []
    #expect(views.count == 2)
    #expect(views.first === animator.black)
    #expect(views.last === animator.glass)
    #expect(animator.glass.style == Config.glassStyle)  // an NSGlassEffectView, by its type
  }

  @Test func drawingTheShapeFollowsTheTrackInTheScreensCoordinates() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    let track = try #require(track(.morph))
    animator.configure(track: track, screenFrame: screen)
    #expect(animator.shapeWindow?.isVisible == false)  // configured, not shown

    // At the camera: the small capsule, with nothing visible of it.
    animator.apply(t: 0)
    #expect(animator.glass.frame == dot)
    #expect(animator.black.frame == dot)
    #expect(animator.glass.radii == CornerRadii(dot.height / 2))
    #expect(animator.black.alphaValue == 0)
    #expect(animator.glass.alphaValue == 0)

    // Where the fade ends the camera opacity is 1: the alphas are the cross-dissolve's own, 0.8 of
    // black and 0.2 of glass.
    animator.apply(t: fadePortion)
    #expect(abs(animator.black.alphaValue - (1 - fadePortion)) < 1e-9)
    #expect(abs(animator.glass.alphaValue - fadePortion) < 1e-9)
    // Halfway through it, the shape is half there: the camera opacity (0.5) is multiplied into
    // both alphas, 0.9 of black and 0.1 of glass at this `t`, so 0.45 and 0.05. A product of
    // floating-point values, so compared with a tolerance.
    animator.apply(t: fadePortion / 2)
    #expect(abs(animator.black.alphaValue - 0.5 * 0.9) < 1e-6)
    #expect(abs(animator.glass.alphaValue - 0.5 * 0.1) < 1e-6)

    animator.apply(t: 1)
    #expect(animator.glass.frame == panel)
    #expect(animator.glass.radii == radii)
    #expect(animator.black.alphaValue == 0)
    #expect(animator.glass.alphaValue == 1)
    #expect(animator.progress == 1)
  }

  @Test func theShapeWindowCoversTheScreenExactlyAndTheDotStartsAtTheCutoutsCentreInItsCoordinates()
    throws
  {
    _ = NSApplication.shared
    // The built-in display, and one placed to the left of it, as with an external display. An
    // odd width of 11 puts the dot on a half point (750.5), which a window frame cannot hold.
    let oddDot = NSRect(x: 750.5, y: 969, width: 11, height: 8)
    for origin in [CGPoint(x: 0, y: 0), CGPoint(x: -1512, y: 0), CGPoint(x: 1512, y: -200)] {
      let animator = PanelAnimator()
      let screenThere = NSRect(origin: origin, size: screen.size)
      let cutoutThere = cutout.offsetBy(dx: origin.x, dy: origin.y)
      let panelThere = panel.offsetBy(dx: origin.x, dy: origin.y)
      let track = try #require(
        PanelAnimator.track(
          kind: .morph, cutout: cutoutThere, panelFrame: panelThere, panelCornerRadii: radii,
          screenFrame: screenThere, dotSize: CGSize(width: 11, height: 8),
          fadePortion: fadePortion))
      animator.configure(track: track, screenFrame: screenThere)

      // The helper's own frame is the screen's: a window frame, so whole points only.
      #expect(animator.shapeWindow?.frame == screenThere)

      // At t = 0 the dot is at the cutout's centre, in the helper's coordinates: the dot minus
      // the screen's origin. Its half points are kept, since it is a layer inside the window,
      // not the window.
      animator.apply(t: 0)
      #expect(animator.glass.frame == oddDot)
      #expect(animator.black.frame == oddDot)
      #expect(animator.black.frame.minX == 750.5)
      #expect(animator.black.frame.width == 11)

      animator.apply(t: 1)
      #expect(animator.glass.frame == panel)
    }
  }

  @Test func theShapeNeverGoesPastTheCameraOnTheWayBackIntoIt() throws {
    _ = NSApplication.shared
    let animator = PanelAnimator()
    let track = try #require(track(.morph))
    animator.configure(track: track, screenFrame: screen)
    // A spring running backwards overshoots to a negative t: the dot must stay at the camera
    // and not swing out beside it, and nothing of it shows.
    animator.apply(t: -0.03)
    #expect(animator.black.frame == dot)
    #expect(animator.glass.frame == dot)
    #expect(animator.black.alphaValue == 0)
    #expect(animator.glass.alphaValue == 0)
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
        kind: .fade, cutout: nil, panelFrame: panelThere, panelCornerRadii: CornerRadii(16),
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
