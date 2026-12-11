import AppKit
import QuartzCore

/// How the panel shows and hides.
enum AnimationKind: Equatable {
  /// A small black capsule grows out of the camera into the panel, turning into glass.
  case morph
  /// A glass shape slides in from the left edge of the screen while it fades in.
  case slideFade
  /// The glass shape fades in place.
  case fade
  /// No animation: the panel just appears.
  case none
}

/// Where showing and hiding stands, so that Cmd+` pressed during an animation always ends in a
/// consistent state.
enum PanelPhase: Equatable {
  case hidden, opening, open, closing

  /// What a Cmd+` press leads to: what is open or opening closes, what is hidden or closing opens.
  var afterPress: PanelPhase {
    switch self {
    case .hidden, .closing: .opening
    case .open, .opening: .closing
    }
  }

  /// The animation of this phase ended.
  var afterAnimation: PanelPhase {
    switch self {
    case .opening: .open
    case .closing: .hidden
    case .hidden, .open: self
    }
  }
}

/// The radius of each of the four corners of a shape.
struct CornerRadii: Equatable {
  var topLeft: CGFloat
  var topRight: CGFloat
  var bottomLeft: CGFloat
  var bottomRight: CGFloat

  /// The same radius on every corner.
  init(_ radius: CGFloat) {
    self.init(topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius)
  }

  init(topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
    self.topLeft = topLeft
    self.topRight = topRight
    self.bottomLeft = bottomLeft
    self.bottomRight = bottomRight
  }

  /// The largest of the four.
  var largest: CGFloat { max(max(topLeft, topRight), max(bottomLeft, bottomRight)) }

  /// The path of a rectangle with these corners, in a layer's coordinates (origin at the bottom
  /// left, as AppKit's layers have it). A radius never exceeds half the shorter side.
  func path(in rect: CGRect) -> CGPath {
    let limit = min(rect.width, rect.height) / 2
    let tl = min(topLeft, limit)
    let tr = min(topRight, limit)
    let bl = min(bottomLeft, limit)
    let br = min(bottomRight, limit)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.minX + bl, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - br, y: rect.minY))
    path.addArc(
      tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
      tangent2End: CGPoint(x: rect.maxX, y: rect.minY + br), radius: br)
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - tr))
    path.addArc(
      tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
      tangent2End: CGPoint(x: rect.maxX - tr, y: rect.maxY), radius: tr)
    path.addLine(to: CGPoint(x: rect.minX + tl, y: rect.maxY))
    path.addArc(
      tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
      tangent2End: CGPoint(x: rect.minX, y: rect.maxY - tl), radius: tl)
    path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + bl))
    path.addArc(
      tangent1End: CGPoint(x: rect.minX, y: rect.minY),
      tangent2End: CGPoint(x: rect.minX + bl, y: rect.minY), radius: bl)
    path.closeSubpath()
    return path
  }
}

/// One frame of the shape that the animation draws.
struct ShapeState: Equatable {
  var rect: NSRect
  var cornerRadii: CornerRadii
  /// 1 is a solid black shape, 0 is none.
  var blackOpacity: CGFloat
  /// 1 is the Liquid Glass of the panel, 0 is none.
  var glassOpacity: CGFloat
  /// How visible the whole shape is, black and glass together: 1 is fully, 0 is not at all. It is
  /// multiplied into the two alphas above, which cross-dissolve along the track.
  var cameraOpacity: CGFloat = 1
}

/// The shape between its first and its last state, for a progress `t` from 0 to 1.
struct ShapeTrack: Equatable {
  let start: ShapeState
  let end: ShapeState
  /// The fraction of the track, from `start`, over which `cameraOpacity` goes from the start's to
  /// the end's: it is the end's from there on. 0 (or less) means over the whole track, as every
  /// other value.
  var fadePortion: CGFloat = 0

  /// Exact at `t = 0` and `t = 1`, and linear in between, so every value is monotonic. The
  /// camera opacity is a function of `t` alone, `min(1, t / fadePortion)` for a fade, so it is the
  /// same at the same `t` going either way, and a reverse started partway has no jump. A spring
  /// can overshoot `t` a little past 1: the rectangle then goes a little past the panel, while
  /// the opacities stay within 0...1 and the radii within 0...
  func state(at t: CGFloat) -> ShapeState {
    func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a * (1 - t) + b * t }
    let fadeT = min(1, max(0, fadePortion > 0 ? t / fadePortion : t))
    return ShapeState(
      rect: NSRect(
        x: mix(start.rect.minX, end.rect.minX), y: mix(start.rect.minY, end.rect.minY),
        width: mix(start.rect.width, end.rect.width),
        height: mix(start.rect.height, end.rect.height)),
      cornerRadii: CornerRadii(
        topLeft: max(0, mix(start.cornerRadii.topLeft, end.cornerRadii.topLeft)),
        topRight: max(0, mix(start.cornerRadii.topRight, end.cornerRadii.topRight)),
        bottomLeft: max(0, mix(start.cornerRadii.bottomLeft, end.cornerRadii.bottomLeft)),
        bottomRight: max(0, mix(start.cornerRadii.bottomRight, end.cornerRadii.bottomRight))),
      blackOpacity: min(1, max(0, mix(start.blackOpacity, end.blackOpacity))),
      glassOpacity: min(1, max(0, mix(start.glassOpacity, end.glassOpacity))),
      cameraOpacity: min(
        1, max(0, start.cameraOpacity + (end.cameraOpacity - start.cameraOpacity) * fadeT)))
  }
}

/// A spring that settles at 1 (see `progress`).
enum Spring {
  /// How much the spring is damped: below 1 it overshoots a little before it settles.
  static let damping = 0.8
  /// Natural frequency, in radians per duration. It sets how much of the duration the motion
  /// takes: at 8 the shape covers half of the way by a fifth of the duration and nine tenths by half
  /// of it, and is at rest by the end (14 was over within a fifth, too quick to see).
  static let frequency = 8.0

  /// The spring's position at `u`, the fraction of the duration that has passed (0...1). Exactly 0
  /// at 0 and exactly 1 from 1 on, with a small overshoot in between.
  static func progress(_ u: Double) -> Double {
    if u <= 0 { return 0 }
    if u >= 1 { return 1 }
    let zeta = damping
    let damped = frequency * (1 - zeta * zeta).squareRoot()
    let decay = exp(-zeta * frequency * u)
    return 1 - decay * (cos(damped * u) + zeta / (1 - zeta * zeta).squareRoot() * sin(damped * u))
  }
}

/// Draws the animation of the panel showing and hiding. The real panel keeps its final frame the
/// whole time (the terminal never reflows): a separate, click-through window covering the screen
/// draws a shape that goes between its start and the panel, and the panel fades in over it.
@MainActor
final class PanelAnimator {
  // MARK: Pure decisions

  /// The camera cutout, from the two areas either side of it (`NSScreen.auxiliaryTopLeftArea` and
  /// `auxiliaryTopRightArea`): the gap between them, as high as they are, at the top of the screen,
  /// in the same coordinates as `screenFrame`. The SDK does not say whether the areas are in those
  /// global coordinates or in the screen's own, which differ for a screen that does not start at
  /// x = 0 (a display placed beside another): areas that start at the screen's own origin, not at
  /// its frame's, are taken as the screen's own and moved to the frame. `nil` with no such areas,
  /// or no gap.
  nonisolated static func cutoutRect(
    auxiliaryTopLeft: NSRect?, auxiliaryTopRight: NSRect?, screenFrame: NSRect
  ) -> NSRect? {
    guard let left = auxiliaryTopLeft, let right = auxiliaryTopRight,
      right.minX > left.maxX
    else { return nil }
    let height = max(left.height, right.height)
    guard height > 0 else { return nil }
    let isLocal = abs(left.minX - screenFrame.minX) >= 1 && abs(left.minX) < 1
    let shift = isLocal ? screenFrame.minX : 0
    return NSRect(
      x: left.maxX + shift, y: screenFrame.maxY - height, width: right.minX - left.maxX,
      height: height)
  }

  /// Which animation to use. Reduce Motion gives a fade, even with a cutout. A duration of 0 means
  /// no animation: `duration` is the camera morph's, `fallbackDuration` the slide and the fades'.
  nonisolated static func animationKind(
    cutout: NSRect?, reduceMotion: Bool, cameraEnabled: Bool, duration: Double,
    fallbackDuration: Double
  ) -> AnimationKind {
    if reduceMotion { return fallbackDuration > 0 ? .fade : .none }
    if cutout != nil && cameraEnabled { return duration > 0 ? .morph : .none }
    return fallbackDuration > 0 ? .slideFade : .none
  }

  /// The small capsule at the camera: `size`, kept inside the cutout, centred on the cutout's
  /// centre. The cutout is the whole reserved zone, larger than the camera's hole in it.
  nonisolated static func cameraDot(in cutout: NSRect, size: CGSize) -> NSRect {
    let width = min(max(size.width, 0), cutout.width)
    let height = min(max(size.height, 0), cutout.height)
    return NSRect(
      x: cutout.midX - width / 2, y: cutout.midY - height / 2, width: width, height: height)
  }

  /// The shape's first and last state for `kind`: `nil` for `.none`, and for a `.morph` with no
  /// cutout. The morph starts as a small black capsule (a radius of half its height), the
  /// `dotSize`, at the cutout's centre, invisible: it fades in over the first `fadePortion` of
  /// the track (not at all with 0 or less; more than 1 is taken as 1). It ends as the panel's
  /// glass, with the panel's own four radii. The slide starts just off the left edge of the screen.
  nonisolated static func track(
    kind: AnimationKind, cutout: NSRect?, panelFrame: NSRect, panelCornerRadii: CornerRadii,
    screenFrame: NSRect, dotSize: CGSize = Config.cameraDotSize,
    fadePortion: CGFloat = Config.cameraFadePortion
  ) -> ShapeTrack? {
    let end = ShapeState(
      rect: panelFrame, cornerRadii: panelCornerRadii, blackOpacity: 0, glassOpacity: 1)
    switch kind {
    case .morph:
      guard let cutout else { return nil }
      let dot = cameraDot(in: cutout, size: dotSize)
      let portion = min(max(fadePortion, 0), 1)
      return ShapeTrack(
        start: ShapeState(
          rect: dot, cornerRadii: CornerRadii(dot.height / 2), blackOpacity: 1, glassOpacity: 0,
          cameraOpacity: portion > 0 ? 0 : 1),
        end: end, fadePortion: portion)
    case .slideFade:
      var start = end
      start.rect.origin.x = screenFrame.minX - panelFrame.width
      start.glassOpacity = 0
      return ShapeTrack(start: start, end: end)
    case .fade:
      var start = end
      start.glassOpacity = 0
      return ShapeTrack(start: start, end: end)
    case .none:
      return nil
    }
  }

  // MARK: The helper window

  /// A window that never takes the keyboard, a click or a place in the window cycle.
  final class ShapeWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
  }

  /// The glass shape of the animation: a real `NSGlassEffectView`, like the panel's background,
  /// with a radius for each corner (one uniform radius, the largest, before macOS 27).
  final class ShapeGlass: NSGlassEffectView {
    var radii = CornerRadii(0) {
      didSet {
        guard radii != oldValue else { return }
        if #available(macOS 27, *) {
          invalidateCornerConfiguration()
        } else {
          cornerRadius = radii.largest
        }
      }
    }

    @available(macOS 27, *)
    override var cornerConfiguration: NSViewCornerConfiguration? {
      .corners(
        topLeftRadius: .fixed(radii.topLeft), topRightRadius: .fixed(radii.topRight),
        bottomLeftRadius: .fixed(radii.bottomLeft), bottomRightRadius: .fixed(radii.bottomRight))
    }
  }

  let glass: ShapeGlass = {
    let view = ShapeGlass(frame: .zero)
    view.style = Config.glassStyle
    view.tintColor = Config.glassTint
    return view
  }()

  /// The black shape, under the glass: a layer with a path mask, since a layer's own corner
  /// radius is the same on every corner.
  let black: NSView = {
    let view = NSView(frame: .zero)
    view.wantsLayer = true
    view.layer?.backgroundColor = NSColor.black.cgColor
    view.layer?.mask = CAShapeLayer()
    return view
  }()

  /// Runs `action` after `delay` seconds. The watchdog's clock: a test passes its own.
  typealias Scheduler =
    @MainActor (_ delay: Double, _ action: @escaping @MainActor () -> Void) ->
    Void

  private let schedule: Scheduler

  /// Puts a window up (`true`) or takes it away (`false`). A test passes its own, so that no
  /// window ever reaches the screen.
  typealias Ordering = @MainActor (_ window: NSWindow, _ front: Bool) -> Void

  private let order: Ordering

  init(
    schedule: @escaping Scheduler = { delay, action in
      Task { @MainActor in
        try? await Task.sleep(for: .seconds(delay))
        action()
      }
    },
    order: @escaping Ordering = { window, front in
      if front { window.orderFrontRegardless() } else { window.orderOut(nil) }
    }
  ) {
    self.schedule = schedule
    self.order = order
  }

  /// Runs `action` after `delay` seconds on the animator's clock, for what must settle with it.
  func after(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
    schedule(delay, action)
  }

  /// Counts the plays, so that the watchdog of an older one does nothing.
  private var playToken = 0

  private var window: ShapeWindow?
  private var screenFrame = NSRect.zero
  private var track: ShapeTrack?
  private var link: CADisplayLink?

  /// Where the shape is on its track, from 0 (the start) to 1 (the panel). A spring can pass 1 a
  /// little while it plays; this is the value it settles at.
  private(set) var progress: Double = 0

  /// The window that draws the shape, for tests: `nil` while it is not up.
  var shapeWindow: NSWindow? { window }

  // The first frame of a play, its range and its clock.
  private var from = 0.0
  private var to = 1.0
  private var startTime: Double?
  private var duration = 0.0
  private var completion: (@MainActor () -> Void)?

  /// Builds the shape window ahead, hidden, so that the first show does not create it.
  func warmUp() {
    if window == nil { window = makeWindow() }
  }

  /// Prepares the shape window for `screenFrame` and `track` without showing it.
  func configure(track: ShapeTrack, screenFrame: NSRect) {
    self.track = track
    self.screenFrame = screenFrame
    let window = self.window ?? makeWindow()
    self.window = window
    window.setFrame(screenFrame, display: false)
    resetAlpha()
  }

  /// Puts the shape window up on `screenFrame` at `t`, above the main menu, and draws the shape.
  /// The window is click-through, never key, on every Space and over full-screen apps, like the
  /// panel. It does not activate the app.
  func present(track: ShapeTrack, screenFrame: NSRect, at t: Double) {
    configure(track: track, screenFrame: screenFrame)
    if let window { order(window, true) }
    apply(t: t)
  }

  func makeWindow() -> ShapeWindow {
    let window = ShapeWindow(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.hidesOnDeactivate = false
    window.isReleasedWhenClosed = false
    // `.statusBar` is above the main menu: the shape starts in the menu bar, at the camera.
    window.level = .statusBar
    // Exactly the panel's, which Step 4 proved over full-screen apps and on every Space.
    window.collectionBehavior = TerminalPanel.collectionBehavior
    let content = NSView(frame: .zero)
    content.addSubview(black)
    content.addSubview(glass)
    window.contentView = content
    return window
  }

  /// Draws the shape at `t`. A spring can pass 1 a little, and the shape then goes slightly past
  /// the panel. It never goes below 0: past the camera the shape would swing out beside it
  /// instead of ending in it.
  func apply(t: Double) {
    guard let track else { return }
    progress = min(max(t, 0), 1)
    let state = track.state(at: CGFloat(max(t, 0)))
    let rect = state.rect.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    black.frame = rect
    (black.layer?.mask as? CAShapeLayer)?.path = state.cornerRadii.path(
      in: CGRect(origin: .zero, size: rect.size))
    black.alphaValue = state.blackOpacity * state.cameraOpacity
    glass.frame = rect
    glass.radii = state.cornerRadii
    glass.alphaValue = state.glassOpacity * state.cameraOpacity
    CATransaction.commit()
  }

  /// Plays the shape from where it is (`from`) to `to`, with a spring that takes `duration`
  /// seconds for the whole way and proportionally less for a part of it, then calls `completion`.
  /// A new play replaces the one running: its completion is never called.
  func play(
    track: ShapeTrack, screenFrame: NSRect, from: Double, to: Double, duration: Double,
    handOff: Double = 0, completion: @escaping @MainActor () -> Void
  ) {
    cancelClock()
    present(track: track, screenFrame: screenFrame, at: from)
    begin(from: from, to: to, duration: duration, handOff: handOff, completion: completion)
  }

  /// Starts the clock of a play on the prepared shape window, and the watchdog behind it. The
  /// display link drives the frames; if it never fires, the watchdog finishes the play by hand
  /// once its duration, the hand-off after it and `Config.animationWatchdogMargin` have passed.
  func begin(
    from: Double, to: Double, duration: Double, handOff: Double = 0,
    completion: @escaping @MainActor () -> Void
  ) {
    cancelClock()
    playToken += 1
    let token = playToken
    self.from = from
    self.to = to
    self.duration = max(duration * abs(to - from), 0.001)
    self.completion = completion
    startTime = nil  // the first callback of the display link sets it
    if let content = window?.contentView {
      let link = content.displayLink(target: self, selector: #selector(step(_:)))
      link.add(to: .main, forMode: .common)
      self.link = link
    }
    // The play's own length, the hand-off that follows on a show (driven by AppKit, not by the
    // display link), and the margin: a normal finish can never be cut short.
    schedule(self.duration + handOff + Config.animationWatchdogMargin) { [weak self] in
      self?.watchdogFired(token)
    }
  }

  @objc private func step(_ link: CADisplayLink) {
    // The clock starts at the first frame, not at the call: on the first show the window can be
    // late to get on screen, and a clock started earlier would have run out before it is seen.
    let start = startTime ?? link.timestamp
    startTime = start
    let u = (link.timestamp - start) / duration
    apply(t: from + (to - from) * Spring.progress(u))
    if u >= 1 { finish() }
  }

  /// Ends the play: the shape at its last state, then the completion, once.
  func finish() {
    let done = completion
    cancelClock()
    apply(t: to)
    done?()
  }

  /// No frame came in time: end the play by hand, unless it already ended or another replaced it.
  private func watchdogFired(_ token: Int) {
    guard token == playToken, completion != nil else { return }
    finish()
  }

  private func cancelClock() {
    link?.invalidate()
    link = nil
    completion = nil
  }

  /// Puts the shape window back to fully opaque, over a hand-off fade that may still be running.
  func resetAlpha() {
    guard let window else { return }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0
      window.animator().alphaValue = 1
    }
    window.alphaValue = 1
  }

  /// Stops any play and takes the shape window away. The window is kept for the next time.
  func stop() {
    cancelClock()
    if let window { order(window, false) }
    resetAlpha()
  }
}
