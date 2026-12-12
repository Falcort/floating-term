import AppKit

/// The floating panel that holds the glass background.
///
/// It is a titled window with all its chrome hidden, so that macOS itself makes the window
/// shape: the corners then match a native window, including the one next to a rounded display
/// corner. A borderless window has no such shape.
class TerminalPanel: NSPanel {
  /// The terminal inside the glass, and the shell running in it.
  let terminalHost: TerminalHost

  /// How the panel, and the animation's shape window, behave across Spaces and full-screen apps.
  /// One value for both, so that the shape appears wherever the panel does.
  static let collectionBehavior: NSWindow.CollectionBehavior = [
    .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle,
  ]

  /// Draws the shape that the panel shows and hides through (see `PanelAnimator`).
  let shapeAnimator: PanelAnimator

  /// Where showing and hiding stands: Cmd+` during an animation reverses it.
  private(set) var phase: PanelPhase = .hidden

  /// Counts every show and hide, so that the end of an older animation is ignored.
  private var generation = 0

  /// The shape of the last show, played backwards by the hide that follows.
  private var shown: (track: ShapeTrack, screenFrame: NSRect, duration: Double)?

  /// Whether the panel hides when it stops being key (`Config.hidesOnFocusLoss`). A parameter,
  /// so that tests set it.
  let hidesOnFocusLoss: Bool

  /// `true` while the panel takes the keyboard from the opening shape (the hand-off): the opening
  /// shape then resigns key, which is not a loss of focus and never hides the panel.
  private var isHandingOver = false

  /// The display the panel was last placed on, to keep it there when the screens change.
  private var currentDisplayID: CGDirectDisplayID?

  /// The launch show, asked while no screen existed (a failed shortcut registration at launch,
  /// whose message nothing else would show): the first screen change that brings a screen does it.
  /// Only that case is pending: a later press of Cmd+` with no display is dropped.
  private(set) var showPending = false

  init(
    shellPath: String? = Config.shellPath, shapeAnimator: PanelAnimator = PanelAnimator(),
    hidesOnFocusLoss: Bool = Config.hidesOnFocusLoss
  ) {
    terminalHost = TerminalHost(shellPath: shellPath)
    self.shapeAnimator = shapeAnimator
    self.hidesOnFocusLoss = hidesOnFocusLoss
    // `.titled` and `.fullSizeContentView`: AppKit then creates no close, minimise or zoom
    // button, so there is nothing to hide. Adding `.closable`, `.miniaturizable` or `.resizable`
    // would create all three. `.nonactivatingPanel` lets the panel take the keyboard without
    // activating the app: the menu bar stays the previous app's, and hiding the panel leaves
    // that app where it was. It must be in the mask given to `init`: a mask changed afterwards
    // does not reach the window server's tags.
    super.init(
      contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
      backing: .buffered, defer: false)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    isMovable = false
    // Both lines are needed: together they remove the titled window's own full-size
    // `NSVisualEffectView` background, which would put a system blur under the glass.
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    // No system animation when the panel is ordered in or out: the system's fade (about 0.2 s, at a
    // window alpha below 1) would switch the glass off (plan #23). The animation is the shape's.
    animationBehavior = .none
    // NSPanel hides itself when the app is not active, and this app never is.
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    collectionBehavior = Self.collectionBehavior
    let glass = GlassContainer()
    contentView = glass
    glass.host(terminalHost.view)
    // A shell that exited and was replaced hides the panel; the next show brings a fresh prompt.
    terminalHost.onShellRestarted = { [weak self] in self?.hide() }
    shapeAnimator.warmUp()
    // The opening shape holds the keyboard while it plays, and forwards every key event here.
    let opening = shapeAnimator.openingWindow
    opening.forwardKey = { [weak self] event in self?.sendEvent(event) }
    opening.forwardKeyEquivalent = { [weak self] event in
      self?.performKeyEquivalent(with: event) ?? false
    }
    opening.onResignKey = { [weak self] in self?.openingShapeResignedKey() }
    // A click inside the panel then gives the keyboard to the terminal.
    initialFirstResponder = terminalHost.view
    makeFirstResponder(terminalHost.view)
  }

  /// A borderless panel never becomes key (so never gets the keyboard) unless told so.
  override var canBecomeKey: Bool { true }

  /// The panel stopped being the window that takes the keyboard (another app's window was
  /// clicked, or Cmd+Tab went to another app): it hides, if `hidesOnFocusLoss` says so. Hiding
  /// orders the panel out, which resigns key once more, and by then the phase is `.closing`.
  /// Nothing inside the panel resigns key: clicks, selection, Escape and the shortcuts stay in it,
  /// and the animation's shape window is never key.
  override func resignKey() {
    super.resignKey()
    if hidesOnFocusLoss, !isBeingPlaced, phase == .opening || phase == .open { hide() }
  }

  /// The opening shape stopped being key during the play because another window took the keyboard:
  /// the panel hides, as it does when it loses the keyboard itself. The hand-off's own resign never
  /// does (`isHandingOver`).
  func openingShapeResignedKey() {
    if hidesOnFocusLoss, !isHandingOver, phase == .opening { hide() }
  }

  /// Escape must reach the terminal (vim), never close the panel.
  override func cancelOperation(_ sender: Any?) {}

  /// The standard shortcuts. The app has no main menu, so nothing else maps Cmd+C to a copy:
  /// the panel handles the Command-only ones itself, and passes every other key on, so that the
  /// terminal keeps its own handling (Option stays a plain modifier, Control+C reaches the shell).
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.type == .keyDown,
      let shortcut = Shortcut.from(
        characters: event.charactersIgnoringModifiers ?? "", modifiers: event.modifierFlags,
        selectionActive: terminalHost.view.selectionActive)
    else { return super.performKeyEquivalent(with: event) }
    perform(shortcut)
    return true
  }

  /// Does what `shortcut` stands for. `quit` is a parameter so that a test never ends the process.
  func perform(_ shortcut: Shortcut, quit: () -> Void = { NSApp.terminate(nil) }) {
    switch shortcut {
    case .copy: terminalHost.copySelection()
    case .paste: terminalHost.paste()
    case .selectAll: terminalHost.selectAll()
    case .clear: terminalHost.clear()
    case .biggerFont: terminalHost.changeFontSize(by: Config.fontSizeStep)
    case .smallerFont: terminalHost.changeFontSize(by: -Config.fontSizeStep)
    case .quit: quit()  // Ends the shell too: quitting is not hiding.
    case .nothing: break
    }
  }

  /// The panel frame for a screen's `visibleFrame`: the left `widthRatio` of it, full height,
  /// inset by `margin` on every side. `nonisolated`: it is pure, so it must not inherit
  /// `NSPanel`'s main-actor isolation.
  nonisolated static func frame(
    in visibleFrame: NSRect,
    widthRatio: CGFloat = Config.panelWidthRatio,
    margin: CGFloat = Config.panelMargin
  ) -> NSRect {
    NSRect(
      x: visibleFrame.minX + margin,
      y: visibleFrame.minY + margin,
      width: visibleFrame.width * widthRatio - 2 * margin,
      height: visibleFrame.height - 2 * margin)
  }

  /// Whether `new` is really another frame than `old`. AppKit rounds a window's frame to whole
  /// device pixels (588.8 pt reads back as 589), so a difference under a point is no move.
  nonisolated static func needsMove(from old: NSRect, to new: NSRect) -> Bool {
    abs(old.minX - new.minX) > 1 || abs(old.minY - new.minY) > 1
      || abs(old.width - new.width) > 1 || abs(old.height - new.height) > 1
  }

  /// Gives the panel `newFrame`, if that is a move. macOS computes the corners that follow the
  /// display's rounded corners only at the `.normal` window level, so the level is lowered for
  /// the `setFrame` and put back after it. Set at `.floating` (also in `init`, with an empty
  /// frame), the bottom-left corner would be a plain 16 pt one.
  func move(to newFrame: NSRect) {
    guard Self.needsMove(from: frame, to: newFrame) else { return }
    // Lowering the level of a panel that may be key can make it resign key for a moment: that
    // is not focus lost, so the focus-loss hide does nothing while the panel is placed.
    isBeingPlaced = true
    defer { isBeingPlaced = false }
    level = .normal
    setFrame(newFrame, display: true)
    level = .floating
  }

  /// `true` while `move(to:)` places the panel.
  private(set) var isBeingPlaced = false

  /// The connected screens. A test overrides it, to have none or to change them.
  var connectedScreens: [NSScreen] { NSScreen.screens }

  /// The index in `screens` of the screen under the mouse, else the main screen, else the first
  /// one. `nil` when there is no screen at all.
  private func indexUnderMouse(in screens: [NSScreen]) -> Int? {
    ScreenChoice.index(
      frames: screens.map(\.frame), mouse: NSEvent.mouseLocation,
      mainIndex: NSScreen.main.flatMap { screens.firstIndex(of: $0) })
  }

  /// The screen under the mouse, else the main screen, else the first one. `nil` when there is
  /// no screen at all.
  private func screenUnderMouse() -> NSScreen? {
    let screens = connectedScreens
    return indexUnderMouse(in: screens).map { screens[$0] }
  }

  /// The frame the panel takes on `screen`. A test overrides it to move the visible frame, as a
  /// Dock that hides or shows does.
  func placementFrame(for screen: NSScreen) -> NSRect { Self.frame(in: screen.visibleFrame) }

  /// A step of bringing the panel up.
  enum Action: Equatable {
    case position, startShell, orderFront
  }

  /// What to do to bring the panel up. With no screen: nothing, so that the shortcut can be
  /// installed at launch anyway and the first show that finds a screen does the work. The shell
  /// is started once, after the frame is set, so that it sees the right rows and columns.
  nonisolated static func actions(hasScreen: Bool, shellStarted: Bool, showing: Bool) -> [Action] {
    guard hasScreen else { return [] }
    var actions: [Action] = [.position]
    if !shellStarted { actions.append(.startShell) }
    if showing { actions.append(.orderFront) }
    return actions
  }

  /// Text written in the terminal just before the shell starts, once: it then shows with the
  /// first panel, even when no screen was there at launch.
  var startupMessage: String?

  /// Brings the panel up on the screen under the mouse: positions it (hidden), starts the shell
  /// if it is not running yet, and shows the panel when `showing` is true. Showing makes the
  /// panel key with the terminal as first responder, so the user types right away, without
  /// activating the app. With no screen it does nothing and does not crash, but a show that was
  /// asked stays pending until a screen change brings one.
  func prepare(showing: Bool) {
    let screen = screenUnderMouse()
    if showing { showPending = screen == nil }
    for action in Self.actions(
      hasScreen: screen != nil, shellStarted: terminalHost.shellStarts > 0, showing: showing)
    {
      switch action {
      case .position:
        if let screen {
          move(to: placementFrame(for: screen))
          currentDisplayID = screen.displayID
        }
        layoutIfNeeded()
      case .startShell:
        if let message = startupMessage {
          terminalHost.view.feed(text: message)
          startupMessage = nil
        }
        terminalHost.startShell()
      case .orderFront:
        orderFrontRegardless()
        makeKey()
        makeFirstResponder(terminalHost.view)
        phase = .open
      }
    }
  }

  /// Shows the panel: out of the camera cutout, in from the left edge, or at once. The real panel
  /// is placed as always, at its final frame, hidden by a window alpha of 0, and made key at once,
  /// so that the first keystrokes reach the terminal while the shape plays. When the shape arrives,
  /// the panel takes over (see `finishShow`). With Reduce Motion the glass appears at once, with
  /// no shape, and only the terminal's content fades in. With no animation it is today's
  /// `prepare(showing: true)`.
  func show() {
    // A press of Cmd+` with no display is dropped: it must not pop the panel up, and take the
    // keyboard, when a display comes back later.
    guard let screen = screenUnderMouse() else { return }
    generation += 1
    let token = generation
    let wasClosing = phase == .closing
    phase = .opening
    prepare(showing: false)

    let kind = animationKind(on: screen)
    guard let shape = shape(on: screen, kind: kind) else {
      shapeAnimator.stop()
      shown = nil
      alphaValue = 1
      terminalHost.view.alphaValue = kind == .fade ? 0 : 1
      prepare(showing: true)
      if kind == .fade { fadeContentIn() }
      return
    }
    shown = (shape.track, screen.frame, shape.duration)
    alphaValue = 0
    // The panel's window goes to alpha 1 when the shape hands over to it, so that its glass stays
    // glass; only the terminal's content fades in, from invisible.
    terminalHost.view.alphaValue = 0
    // The panel is up at alpha 0 and not key: the opening shape takes the keyboard, so that its
    // glass is drawn as the key panel's will be, and the panel takes it at the hand-off.
    orderFrontRegardless()
    makeFirstResponder(terminalHost.view)
    shapeAnimator.play(
      track: shape.track, screenFrame: screen.frame,
      from: wasClosing ? shapeAnimator.progress : 0, to: 1, duration: shape.duration,
      handOff: Config.fallbackAnimationDuration, role: .opening
    ) { [weak self] in self?.finishShow(token) }
    shapeAnimator.takeAway(.closing)
    shapeAnimator.makeOpeningKey()
  }

  /// The terminal's content fades in over `Config.fallbackAnimationDuration`, the glass behind it
  /// staying at full opacity.
  private func fadeContentIn() {
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Config.fallbackAnimationDuration
      self.terminalHost.view.animator().alphaValue = 1
    }
  }

  /// The camera cutout of `screen`, and whether Reduce Motion is on: what the kind of animation
  /// depends on. A test overrides them to pin the morph on any machine.
  func cutout(on screen: NSScreen) -> NSRect? {
    PanelAnimator.cutoutRect(
      auxiliaryTopLeft: screen.auxiliaryTopLeftArea,
      auxiliaryTopRight: screen.auxiliaryTopRightArea,
      screenFrame: screen.frame)
  }

  var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// Which animation shows and hides the panel on `screen`.
  private func animationKind(on screen: NSScreen) -> AnimationKind {
    PanelAnimator.animationKind(
      cutout: cutout(on: screen), reduceMotion: reduceMotion,
      cameraEnabled: Config.cameraAnimationEnabled, duration: Config.animationDuration,
      fallbackDuration: Config.fallbackAnimationDuration)
  }

  /// The shape that shows and hides the panel on `screen` for `kind`, and how long it plays: `nil`
  /// when there is none (no animation, or Reduce Motion's, which has no shape). The panel must
  /// already be at its final frame there, which the shape ends at.
  private func shape(on screen: NSScreen, kind: AnimationKind) -> (
    track: ShapeTrack, duration: Double
  )? {
    guard
      let track = PanelAnimator.track(
        kind: kind, cutout: cutout(on: screen), panelFrame: frame,
        panelCornerRadii: cornerRadii, screenFrame: screen.frame)
    else { return nil }
    return (track, kind == .morph ? Config.animationDuration : Config.fallbackAnimationDuration)
  }

  /// The radius of each corner of the panel, read from the panel once it is positioned: on
  /// macOS 27 they differ (the corner by a rounded display corner is larger), before that they
  /// are the uniform radius of `Config`.
  var cornerRadii: CornerRadii {
    if #available(macOS 27, *), let radii = contentView?.effectiveCornerRadii {
      return CornerRadii(
        topLeft: radii.topLeft, topRight: radii.topRight, bottomLeft: radii.bottomLeft,
        bottomRight: radii.bottomRight)
    }
    return CornerRadii(Config.cornerRadiusOverride ?? Config.fallbackCornerRadius)
  }

  /// The shape arrived: the real panel takes over, in one turn. Its window goes to alpha 1, it
  /// becomes key with the terminal as first responder (the opening shape resigns key: not a loss of
  /// focus), then the opening shape window is taken away, so no frame shows both at full strength
  /// and none shows neither, and only the terminal's content fades in. The shape ended exactly on
  /// the panel's frame and radii, and both are glass at alpha 1 and key: a window alpha below 1
  /// would have switched the glass off, and a not-key shape would have been drawn lighter or darker
  /// than the key panel (plan #23). The shape window has no system animation
  /// (`animationBehavior = .none`): by default macOS would fade it out over about 0.2 s, over the
  /// panel's glass and at a window alpha below 1, which is a blink.
  private func finishShow(_ token: Int) {
    guard token == generation else { return }
    takeTheKeyboard()
    fadeContentIn()
    // The state does not wait for AppKit's animation: it settles on the animator's own clock.
    shapeAnimator.after(Config.fallbackAnimationDuration) { [weak self] in
      guard let self, token == self.generation else { return }
      self.terminalHost.view.alphaValue = 1
      self.phase = self.phase.afterAnimation
    }
  }

  /// The hand-off, as far as the windows go: the panel at alpha 1, key, with the terminal as first
  /// responder, then the opening shape away.
  private func takeTheKeyboard() {
    isHandingOver = true
    defer { isHandingOver = false }
    alphaValue = 1
    makeKey()
    makeFirstResponder(terminalHost.view)
    shapeAnimator.stop()
  }

  /// Hides the panel. It goes at once, so that the keyboard is back in the previous app right
  /// away, and the shape plays backwards, into the camera. The shape window goes up **first**, on
  /// the panel's frame and radii (or where the opening had got to), and the panel orders out right
  /// after, in the same turn: no frame shows the panel's glass alone, and none shows neither. The
  /// shell keeps running: it is never terminated by hiding.
  func hide() {
    guard phase == .opening || phase == .open else { return }
    generation += 1
    let token = generation
    phase = .closing
    guard let shown else {
      orderOut(nil)
      terminalHost.view.alphaValue = 1
      phase = .hidden
      return
    }
    // The closing shape goes up first, and it is never key: then the opening shape, if the opening
    // is not over, and the panel go, in the same turn, so that the keyboard is back in the previous
    // app at once.
    shapeAnimator.play(
      track: shown.track, screenFrame: shown.screenFrame, from: shapeAnimator.progress, to: 0,
      duration: shown.duration, role: .closing
    ) { [weak self] in
      guard let self, token == self.generation else { return }
      self.shapeAnimator.stop()
      self.phase = self.phase.afterAnimation
    }
    shapeAnimator.takeAway(.opening)
    orderOut(nil)
    terminalHost.view.alphaValue = 1
  }

  func toggle() {
    if phase.afterPress == .opening { show() } else { hide() }
  }

  /// The screens changed (`NSApplication.didChangeScreenParametersNotification`, on the main
  /// thread). What to do is `ScreenChange.reaction`.
  func screensChanged() {
    switch ScreenChange.reaction(
      phase: phase, showPending: showPending, hasScreen: !connectedScreens.isEmpty)
    {
    case .nothing: break
    case .showNow: prepare(showing: true)  // as at launch: no animation, with its startup message
    case .replace: replace()
    case .finishOpeningThenReplace:
      finishOpeningNow()
      replace()
    }
  }

  /// Cuts an opening short: the shape stops, the panel is opaque and open. Bumping the generation
  /// makes the end of the animation that was running do nothing.
  private func finishOpeningNow() {
    generation += 1
    shapeAnimator.finish()
    takeTheKeyboard()
    terminalHost.view.alphaValue = 1
    phase = .open
  }

  /// Puts the open panel in its place again, with no animation, on the screen it is on if that is
  /// still connected, else on the one under the mouse. The shape of the next hide follows it.
  private func replace() {
    let screens = connectedScreens
    guard
      let index = ScreenChoice.replacementIndex(
        displayIDs: screens.map(\.displayID), current: currentDisplayID,
        underMouse: indexUnderMouse(in: screens))
    else { return }
    let screen = screens[index]
    currentDisplayID = screen.displayID
    move(to: placementFrame(for: screen))
    layoutIfNeeded()
    shown = shape(on: screen, kind: animationKind(on: screen)).map {
      ($0.track, screen.frame, $0.duration)
    }
  }
}
