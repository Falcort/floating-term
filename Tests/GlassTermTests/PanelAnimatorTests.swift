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

  private func track(_ kind: AnimationKind) -> ShapeTrack? {
    PanelAnimator.track(
      kind: kind, cutout: cutout, panelFrame: panel, panelCornerRadii: radii, screenFrame: screen)
  }

  @Test func theMorphStartsAsABlackPillAtTheCutoutAndEndsAsThePanelsGlass() throws {
    let morph = try #require(track(.morph))
    #expect(morph.start.rect == cutout)
    #expect(morph.start.cornerRadii == CornerRadii(cutout.height / 2))  // a pill
    #expect(morph.start.blackOpacity == 1)
    #expect(morph.start.glassOpacity == 0)
    #expect(morph.end.rect == panel)
    #expect(morph.end.cornerRadii == radii)
    #expect(morph.end.blackOpacity == 0)
    #expect(morph.end.glassOpacity == 1)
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
      #expect(state.cornerRadii.topLeft <= previous.cornerRadii.topLeft)  // 20 down to 16
      #expect(state.cornerRadii.topRight <= previous.cornerRadii.topRight)
      #expect(state.cornerRadii.bottomLeft >= previous.cornerRadii.bottomLeft)  // 20 up to 27.13
      #expect(state.cornerRadii.bottomRight <= previous.cornerRadii.bottomRight)
      #expect(state.blackOpacity <= previous.blackOpacity)
      #expect(state.glassOpacity >= previous.glassOpacity)
      previous = state
    }
  }

  @Test func aSpringOvershootKeepsTheOpacitiesAndTheRadiusInRange() throws {
    let morph = try #require(track(.morph))
    let past = morph.state(at: 1.1)
    #expect(past.blackOpacity == 0)
    #expect(past.glassOpacity == 1)
    #expect(past.cornerRadii.topLeft >= 0 && past.cornerRadii.bottomRight >= 0)
    let before = morph.state(at: -0.1)
    #expect(before.blackOpacity == 1)
    #expect(before.glassOpacity == 0)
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
    #expect(peak < 1.1)  // a small overshoot
    #expect(abs(Spring.progress(0.99) - 1) < 0.01)  // no jump at the end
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
    #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
    #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
    #expect(window.collectionBehavior.contains(.ignoresCycle))
    #expect(!window.isOpaque)
    #expect(!window.hasShadow)
    #expect(!window.isVisible)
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

    animator.apply(t: 0)
    #expect(animator.glass.frame == cutout)
    #expect(animator.black.frame == cutout)
    #expect(animator.glass.radii == CornerRadii(cutout.height / 2))
    #expect(animator.black.alphaValue == 1)
    #expect(animator.glass.alphaValue == 0)

    animator.apply(t: 1)
    #expect(animator.glass.frame == panel)
    #expect(animator.glass.radii == radii)
    #expect(animator.black.alphaValue == 0)
    #expect(animator.glass.alphaValue == 1)
    #expect(animator.progress == 1)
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
}
