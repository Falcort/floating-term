import AppKit
import QuartzCore

/// How the panel shows and hides. The glass is **never at an alpha strictly between 0 and 1**, on
/// its view or on its window: on screen that switches the Liquid Glass off (plan #23). So no kind
/// fades the glass: the morph and the slide move or grow it at full opacity, and only the terminal's
/// content fades.
enum AnimationKind: Equatable {
  /// A glass shape grows out of the camera cutout into the panel, and shrinks back into it.
  case morph
  /// A glass shape slides in from the left edge of the screen, and back out.
  case slide
  /// Reduce Motion: no shape and no motion. The glass appears and disappears at once.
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
}

/// One frame of the shape that the animation draws: the glass at full opacity, at a place, with
/// four corner radii.
struct ShapeState: Equatable {
  var rect: NSRect
  var cornerRadii: CornerRadii
}

/// The shape between its first and its last state, for a progress `t` from 0 to 1.
struct ShapeTrack: Equatable {
  let start: ShapeState
  let end: ShapeState

  /// Exact at `t = 0` and `t = 1`, and linear in between, so every value is monotonic and a
  /// function of `t` alone: it is the same at the same `t` going either way, and a reverse
  /// started partway has no jump. A spring can overshoot `t` a little past 1: the rectangle then
  /// goes a little past the panel, while the radii stay within 0...
  func state(at t: CGFloat) -> ShapeState {
    func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a * (1 - t) + b * t }
    return ShapeState(
      rect: NSRect(
        x: mix(start.rect.minX, end.rect.minX), y: mix(start.rect.minY, end.rect.minY),
        width: mix(start.rect.width, end.rect.width),
        height: mix(start.rect.height, end.rect.height)),
      cornerRadii: CornerRadii(
        topLeft: max(0, mix(start.cornerRadii.topLeft, end.cornerRadii.topLeft)),
        topRight: max(0, mix(start.cornerRadii.topRight, end.cornerRadii.topRight)),
        bottomLeft: max(0, mix(start.cornerRadii.bottomLeft, end.cornerRadii.bottomLeft)),
        bottomRight: max(0, mix(start.cornerRadii.bottomRight, end.cornerRadii.bottomRight))))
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
/// draws a shape that goes between its start and the panel, and the panel takes over from it.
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
    return fallbackDuration > 0 ? .slide : .none
  }

  /// Where the morph starts and ends: a shape of no size at the centre of the reserved zone around
  /// the camera. macOS reports that zone (59 x 40 pt on a MacBook Pro) around a small round hole,
  /// and the display has pixels around the hole, so the shape is invisible at `t = 0` because it
  /// has no size, not because of where it is. It grows from there.
  nonisolated static func cameraPoint(in cutout: NSRect) -> NSRect {
    NSRect(x: cutout.midX, y: cutout.midY, width: 0, height: 0)
  }

  /// The shape's first and last state for `kind`: `nil` for `.fade` and `.none` (no shape), and for
  /// a `.morph` with no cutout. The morph starts as a shape of no size at the cutout's centre,
  /// and ends as the panel's glass, with the panel's own four radii: it appears and disappears **by
  /// size**, not by opacity. The slide starts just off the left edge of the screen, at the panel's
  /// size, and moves in by position only.
  nonisolated static func track(
    kind: AnimationKind, cutout: NSRect?, panelFrame: NSRect, panelCornerRadii: CornerRadii,
    screenFrame: NSRect
  ) -> ShapeTrack? {
    let end = ShapeState(rect: panelFrame, cornerRadii: panelCornerRadii)
    switch kind {
    case .morph:
      guard let cutout else { return nil }
      return ShapeTrack(
        start: ShapeState(rect: cameraPoint(in: cutout), cornerRadii: CornerRadii(0)), end: end)
    case .slide:
      var start = end
      start.rect.origin.x = screenFrame.minX - panelFrame.width
      return ShapeTrack(start: start, end: end)
    case .fade, .none:
      return nil
    }
  }

  // MARK: The helper windows

  /// Which shape window. The **opening** one may be key while it plays, so that its glass matches
  /// the key panel's (a key window's glass is drawn lighter, with a wider shadow: plan #23). It
  /// never takes a click, never activates the app, and forwards every key event to the terminal.
  /// The **closing** one is never key, so that hiding gives the keyboard back at once.
  enum Role: Equatable {
    case opening, closing
  }

  /// A window that never takes a click or a place in the window cycle, and the keyboard only if it
  /// is the opening one, which forwards every key event to where it belongs.
  final class ShapeWindow: NSPanel {
    let role: Role

    /// The glass shape of the animation, in its own window.
    let glass: ShapeGlass = {
      let view = ShapeGlass(frame: .zero)
      view.style = Config.glassStyle
      view.tintColor = Config.glassTint
      return view
    }()

    /// Where the key events of the opening shape go, through one point: the panel's own `sendEvent`
    /// (so that text input, Escape and the shortcuts behave as for the panel), and its
    /// `performKeyEquivalent` for the key equivalents.
    var forwardKey: ((NSEvent) -> Void)?
    var forwardKeyEquivalent: ((NSEvent) -> Bool)?
    /// The opening shape stopped being key because another window took the keyboard.
    var onResignKey: (() -> Void)?

    init(role: Role) {
      self.role = role
      super.init(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
        defer: false)
      isOpaque = false
      backgroundColor = .clear
      // The panel has a shadow, so the shape has the same one: otherwise it would pop in at the
      // hand-off on a show and out on a hide. It follows the glass drawn in the window.
      hasShadow = true
      // No system animation when the window is ordered in or out. By default macOS fades a window
      // out over about 0.2 s, at a window alpha below 1, which on screen switches its glass off
      // (plan #23): at the hand-off that is a blink over the panel's glass, and a hide that comes
      // within the fade finds the shape window still fading.
      animationBehavior = .none
      ignoresMouseEvents = true
      hidesOnDeactivate = false
      isReleasedWhenClosed = false
      // `.statusBar` is above the main menu: the shape starts in the menu bar, at the camera.
      level = .statusBar
      // Exactly the panel's, which Step 4 proved over full-screen apps and on every Space.
      collectionBehavior = TerminalPanel.collectionBehavior
      let content = NSView(frame: .zero)
      content.addSubview(glass)
      contentView = content
    }

    override var canBecomeKey: Bool { role == .opening }
    override var canBecomeMain: Bool { false }

    // The opening shape is key while it plays: every key event goes to the panel, in the order it
    // arrives, none lost or doubled, since the panel takes the keyboard at the hand-off.
    override func sendEvent(_ event: NSEvent) {
      switch event.type {
      case .keyDown, .keyUp, .flagsChanged: forwardKey?(event)
      default: super.sendEvent(event)
      }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
      forwardKeyEquivalent?(event) ?? false
    }

    override func resignKey() {
      super.resignKey()
      onResignKey?()
    }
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

  /// The glass of the window that draws now (see `role`).
  var glass: ShapeGlass { window(role).glass }

  /// Runs `action` after `delay` seconds. The watchdog's clock: a test passes its own.
  typealias Scheduler =
    @MainActor (_ delay: Double, _ action: @escaping @MainActor () -> Void) ->
    Void

  private let schedule: Scheduler

  /// Puts a window up (`true`) or takes it away (`false`). A test passes its own, so that no
  /// window ever reaches the screen.
  typealias Ordering = @MainActor (_ window: NSWindow, _ front: Bool) -> Void

  private let order: Ordering

  /// Makes a window key, with no activation of the app. A test passes its own.
  typealias Keying = @MainActor (_ window: NSWindow) -> Void

  private let makeKey: Keying

  init(
    schedule: @escaping Scheduler = { delay, action in
      Task { @MainActor in
        try? await Task.sleep(for: .seconds(delay))
        action()
      }
    },
    order: @escaping Ordering = { window, front in
      if front { window.orderFrontRegardless() } else { window.orderOut(nil) }
    },
    makeKey: @escaping Keying = { $0.makeKey() }
  ) {
    self.schedule = schedule
    self.order = order
    self.makeKey = makeKey
  }

  /// Runs `action` after `delay` seconds on the animator's clock, for what must settle with it.
  func after(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
    schedule(delay, action)
  }

  /// Counts the plays, so that the watchdog of an older one does nothing.
  private var playToken = 0

  private var windows: [Role: ShapeWindow] = [:]
  private var up: Set<Role> = []
  private var screenFrame = NSRect.zero
  private var track: ShapeTrack?
  private var link: CADisplayLink?

  /// The shape window that draws now, and that a play drives.
  private(set) var role: Role = .opening

  /// Where the shape is on its track, from 0 (the start) to 1 (the panel). A spring can pass 1 a
  /// little while it plays; this is the value it settles at.
  private(set) var progress: Double = 0

  /// The window that draws the shape now, for tests: `nil` while it is not built.
  var shapeWindow: NSWindow? { windows[role] }

  /// The opening shape window, where the panel installs the forwarding of the key events.
  var openingWindow: ShapeWindow { window(.opening) }

  // The first frame of a play, its range and its clock.
  private var from = 0.0
  private var to = 1.0
  private var startTime: Double?
  private var duration = 0.0
  private var completion: (@MainActor () -> Void)?

  /// The shape window of `role`, built when it is first needed.
  private func window(_ role: Role) -> ShapeWindow {
    if let window = windows[role] { return window }
    let window = makeWindow(role: role)
    windows[role] = window
    return window
  }

  /// Builds both shape windows ahead, hidden, so that the first show does not create them.
  func warmUp() {
    _ = window(.opening)
    _ = window(.closing)
  }

  /// Prepares the shape window of `role` for `screenFrame` and `track` without showing it.
  func configure(track: ShapeTrack, screenFrame: NSRect, role: Role = .opening) {
    self.track = track
    self.screenFrame = screenFrame
    self.role = role
    window(role).setFrame(screenFrame, display: false)
  }

  /// Puts the shape window of `role` up on `screenFrame` at `t`, above the main menu, and draws
  /// the shape. The window is click-through, on every Space and over full-screen apps, like the
  /// panel. It does not activate the app.
  func present(track: ShapeTrack, screenFrame: NSRect, at t: Double, role: Role = .opening) {
    configure(track: track, screenFrame: screenFrame, role: role)
    order(window(role), true)
    up.insert(role)
    apply(t: t)
  }

  func makeWindow(role: Role = .closing) -> ShapeWindow {
    ShapeWindow(role: role)
  }

  /// The opening shape takes the keyboard, with no activation of the app: the panel is not key
  /// while the shape plays.
  func makeOpeningKey() {
    makeKey(window(.opening))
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
    glass.frame = rect
    glass.radii = state.cornerRadii
    CATransaction.commit()
    // The window's shadow follows what is drawn in it: it has to be recomputed as the shape moves.
    windows[role]?.invalidateShadow()
  }

  /// Plays the shape from where it is (`from`) to `to`, with a spring that takes `duration`
  /// seconds for the whole way and proportionally less for a part of it, then calls `completion`.
  /// A new play replaces the one running: its completion is never called.
  func play(
    track: ShapeTrack, screenFrame: NSRect, from: Double, to: Double, duration: Double,
    handOff: Double = 0, role: Role = .opening, completion: @escaping @MainActor () -> Void
  ) {
    cancelClock()
    present(track: track, screenFrame: screenFrame, at: from, role: role)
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
    if let content = windows[role]?.contentView {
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

  /// Takes the shape window of `role` away if it is up, without touching the play: a hide puts
  /// the closing shape up first and then takes the opening one away.
  func takeAway(_ role: Role) {
    guard up.contains(role), let window = windows[role] else { return }
    order(window, false)
    up.remove(role)
  }

  /// Stops any play and takes the shape windows away. The windows are kept for the next time.
  func stop() {
    cancelClock()
    takeAway(.opening)
    takeAway(.closing)
  }
}
