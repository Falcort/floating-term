import AppKit
import SwiftTerm
import Testing

@testable import GlassTerm

/// A terminal view that records the requirements it receives. Only the methods that SwiftTerm
/// lets a subclass override can be recorded; none of them touches the pasteboard.
@MainActor
private final class RecordingView: LocalProcessTerminalView {
  var calls: [String] = []

  override func send(source: TerminalView, data: ArraySlice<UInt8>) { calls.append("send") }
  override func scrolled(source: TerminalView, position: Double) { calls.append("scrolled") }
  override func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
    calls.append("rangeChanged")
  }
  override func bell(source: TerminalView, style: BellStyle) { calls.append("bell") }
  override func notification(source: TerminalView, title: String, body: String) {
    calls.append("notification")
  }
  override func selectionFinished(source: TerminalView) { calls.append("selectionFinished") }
  override func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
    calls.append("programStatusChanged")
  }
  override func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities {
    calls.append("kittyClipboardCapabilities")
    return []
  }
}

/// The tests never read or write the real pasteboard: the guard's `clipboardRead` does not
/// reach the view, and `clipboardCopy` (which would write it) is not called.
@MainActor
struct ClipboardReadGuardTests {
  @Test func clipboardReadIsDeniedEvenWithALiveView() {
    let view = RecordingView(frame: .zero)
    let guardian = ClipboardReadGuard(view: view)
    #expect(guardian.clipboardRead(source: view) == nil)
  }

  @Test func theOtherRequirementsAreForwardedToTheView() {
    let view = RecordingView(frame: .zero)
    let guardian = ClipboardReadGuard(view: view)
    view.calls = []  // the view asks for its capabilities once, while it is created
    guardian.send(source: view, data: [0x61])
    guardian.scrolled(source: view, position: 0)
    guardian.rangeChanged(source: view, startY: 0, endY: 1)
    guardian.bell(source: view, style: .sound)
    guardian.notification(source: view, title: "t", body: "b")
    guardian.selectionFinished(source: view)
    guardian.programStatusChanged(source: view, records: [])
    #expect(guardian.kittyClipboardCapabilities(source: view) == [])
    #expect(
      view.calls == [
        "send", "scrolled", "rangeChanged", "bell", "notification", "selectionFinished",
        "programStatusChanged", "kittyClipboardCapabilities",
      ])
  }

  /// SwiftTerm's OSC 52 parser, for a read query, calls the view's `clipboardRead(source: Terminal)`.
  /// With the guard installed, that call reaches the guard and is denied, so the view's own
  /// implementation (which reads the real pasteboard) is never run.
  @Test func theTerminalLevelReadEntryPointIsDenied() {
    let view = RecordingView(frame: .zero)
    let guardian = ClipboardReadGuard(view: view)
    view.terminalDelegate = guardian
    let terminal = Terminal(delegate: view)
    #expect(view.clipboardRead(source: terminal) == nil)
  }

  /// The wiring of the real host: its terminal view is built with the guard installed, so the
  /// OSC 52 read entry point is denied there too. (If the guard were missing, this would read
  /// the real pasteboard and fail.)
  @Test func theTerminalHostInstallsTheGuard() {
    let host = TerminalHost()
    let terminal = Terminal(delegate: host.view)
    #expect(host.view.clipboardRead(source: terminal) == nil)
  }

  /// The guard is the view's `terminalDelegate` after setup, and still is after the shell has
  /// died and the host has started another one (a real `/bin/sh`, killed for real).
  @Test func theGuardStaysInstalledAfterSetupAndAfterARestart() async throws {
    let host = TerminalHost(shellPath: "/bin/sh")
    #expect(host.view.terminalDelegate === host.clipboardGuard)

    host.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
    host.startShell()
    #expect(host.shellStarts == 1)
    // Killed the instant it starts, a shell can exit before SwiftTerm watches it: wait until it is up.
    let upDeadline = Date().addingTimeInterval(5)
    while !host.shellIsInForeground && Date() < upDeadline {
      try await Task.sleep(for: .milliseconds(50))
    }
    // An interactive shell ignores SIGTERM, so `terminate()` would not end it: kill it.
    func killShell() {
      let pid = host.view.process.shellPid
      if pid > 1 { kill(pid, SIGKILL) }
    }
    killShell()
    // Sleeping lets the main queue run, which is where the termination is delivered.
    let deadline = Date().addingTimeInterval(5)
    while host.shellStarts < 2 && Date() < deadline {
      try await Task.sleep(for: .milliseconds(50))
    }
    #expect(host.shellStarts == 2)
    #expect(host.view.terminalDelegate === host.clipboardGuard)

    host.view.processDelegate = nil  // no further restart: end the test's shell
    killShell()
  }

  @Test func withoutAViewTheGuardFailsClosed() {
    // The guard holds its view weakly: once the view is gone, nothing is granted.
    let guardian = {
      let view = RecordingView(frame: .zero)
      return ClipboardReadGuard(view: view)
    }()
    let source = TerminalView(frame: .zero)
    #expect(guardian.clipboardRead(source: source) == nil)
    #expect(guardian.kittyClipboardCapabilities(source: source) == [])
    #expect(guardian.kittyClipboardAvailableMimeTypes(source: source, location: .standard) == nil)
    if case .deny = guardian.kittyClipboardRequestPermission(
      source: source,
      request: .init(
        direction: .read, location: .standard, name: "", mimeTypes: [],
        canRememberPassword: false))
    {
    } else {
      Issue.record("a permission request without a view must be denied")
    }
  }
}
