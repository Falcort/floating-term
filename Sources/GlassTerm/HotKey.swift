import Carbon

/// A global shortcut, registered with Carbon's `RegisterEventHotKey`: it needs no Accessibility
/// permission, and it sees only its own key combination, never other keystrokes.
///
/// The registration lives as long as this object, so the app keeps it for its whole lifetime.
@MainActor
final class HotKey {
  /// Carbon refused the registration; `status` is its `OSStatus`.
  struct Failure: Error {
    let status: OSStatus
  }

  private let action: @MainActor () -> Void
  private var handlerRef: EventHandlerRef?
  private var hotKeyRef: EventHotKeyRef?

  /// Registers the shortcut and calls `action` on the main actor each time it is pressed.
  init(
    keyCode: UInt32, modifiers: UInt32, action: @escaping @MainActor () -> Void
  ) throws(Failure) {
    self.action = action
    let target = GetApplicationEventTarget()
    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    // The C callback cannot capture anything: it gets this object through `userData`.
    var status = InstallEventHandler(
      target, hotKeyPressed, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(),
      &handlerRef)
    guard status == noErr else { throw Failure(status: status) }
    let hotKeyID = EventHotKeyID(signature: 0x474C_544D, id: 1)  // "GLTM"
    status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, target, 0, &hotKeyRef)
    guard status == noErr else {
      RemoveEventHandler(handlerRef)
      throw Failure(status: status)
    }
  }

  fileprivate func fire() {
    action()
  }
}

/// Carbon calls this on the main thread, so the main actor can be assumed.
private func hotKeyPressed(
  _ call: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
  guard let userData else { return OSStatus(eventNotHandledErr) }
  // A raw pointer cannot cross into the main-actor closure under Swift 6, an integer can.
  let address = Int(bitPattern: userData)
  MainActor.assumeIsolated {
    guard let pointer = UnsafeMutableRawPointer(bitPattern: address) else { return }
    Unmanaged<HotKey>.fromOpaque(pointer).takeUnretainedValue().fire()
  }
  return noErr
}
