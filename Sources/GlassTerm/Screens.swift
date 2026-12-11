import AppKit

/// Which screen the panel goes to. Pure functions of the screens' frames, so they are tested with
/// made-up frames.
enum ScreenChoice {
  /// The index, in `frames`, of the screen under `mouse`: the one whose frame contains the point,
  /// edges included, since `NSEvent.mouseLocation` can sit on a screen's top or right edge, which
  /// `NSRect.contains` leaves out. A point inside one screen and on the edge of a neighbour goes to
  /// the one that holds it. Else the main screen, else the first one, else `nil`.
  static func index(frames: [NSRect], mouse: NSPoint, mainIndex: Int?) -> Int? {
    if let inside = frames.firstIndex(where: { $0.contains(mouse) }) { return inside }
    if let onEdge = frames.firstIndex(where: {
      mouse.x >= $0.minX && mouse.x <= $0.maxX && mouse.y >= $0.minY && mouse.y <= $0.maxY
    }) {
      return onEdge
    }
    if let mainIndex, frames.indices.contains(mainIndex) { return mainIndex }
    return frames.isEmpty ? nil : 0
  }

  /// The index, in `displayIDs`, of the screen that the panel goes to when the screens change
  /// under an open panel: the one it is on (matched by its display ID) if it is still connected,
  /// else the one under the mouse (`underMouse`, from `index`).
  static func replacementIndex(
    displayIDs: [CGDirectDisplayID?], current: CGDirectDisplayID?, underMouse: Int?
  ) -> Int? {
    if let current, let same = displayIDs.firstIndex(of: current) { return same }
    return underMouse
  }
}

/// What a change of the screens does to the panel.
enum ScreenChange {
  enum Reaction: Equatable {
    /// Nothing to do: the next show places the panel anyway.
    case nothing
    /// Put the open panel in its place again, with no animation.
    case replace
    /// The opening is cut short (the shape stops, the panel is opaque and open), then as `replace`.
    case finishOpeningThenReplace
    /// A show that was asked while no screen existed is done now.
    case showNow
  }

  /// With no screen: nothing, and no crash. Else a pending show comes first, since the panel is
  /// not up yet. Else an open panel is put in its place again, an opening one is first finished,
  /// and a hidden or closing one waits for its next show.
  static func reaction(phase: PanelPhase, showPending: Bool, hasScreen: Bool) -> Reaction {
    guard hasScreen else { return .nothing }
    if showPending { return .showNow }
    switch phase {
    case .open: return .replace
    case .opening: return .finishOpeningThenReplace
    case .closing, .hidden: return .nothing
    }
  }
}

extension NSScreen {
  /// The display's ID, which stays the same while it is connected (a screen's index does not).
  var displayID: CGDirectDisplayID? {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
  }
}
