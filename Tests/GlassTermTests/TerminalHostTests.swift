import AppKit
import Testing

@testable import GlassTerm

/// These tests run a real `/bin/sh` under the host and kill it for real. An interactive shell
/// ignores SIGTERM, hence SIGKILL. They are `async` and sleep so that the main queue can run,
/// which is where the termination is delivered. The suite is serialized, and the shortcut tests that
/// need a shell join it (`TerminalHostShellShortcutsTests.swift`): forking several shells at once
/// slows the main actor enough to break the restart guard's two-second window.
@Suite(.serialized)
@MainActor
struct TerminalHostTests {
  private final class Counter {
    var value = 0
  }

  func makeHost() -> TerminalHost {
    let host = TerminalHost(shellPath: "/bin/sh")
    host.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
    return host
  }

  func killShell(of host: TerminalHost) {
    let pid = host.view.process.shellPid
    if pid > 1 { kill(pid, SIGKILL) }
  }

  func wait(until condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(5)
    while !condition() && Date() < deadline {
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  /// Waits until the shell is up: it owns the terminal. A shell killed the instant it starts can
  /// exit before SwiftTerm is watching it, and nobody is then told; under load that loses the race.
  func waitUntilUp(_ host: TerminalHost) async throws {
    try await wait { host.shellIsInForeground }
  }

  @Test func aRestartedShellIsAnnounced() async throws {
    let host = makeHost()
    let announced = Counter()
    host.onShellRestarted = { announced.value += 1 }
    host.startShell()
    try await waitUntilUp(host)
    killShell(of: host)
    try await wait { announced.value == 1 }
    #expect(announced.value == 1)
    #expect(host.shellStarts == 2)

    host.view.processDelegate = nil  // end the test's shell without another restart
    killShell(of: host)
  }

  @Test func nothingIsAnnouncedWhenTheRestartGuardGivesUp() async throws {
    let host = makeHost()
    let announced = Counter()
    host.onShellRestarted = { announced.value += 1 }
    host.startShell()
    try await waitUntilUp(host)
    killShell(of: host)  // a quick exit: restarted, and announced
    try await wait { announced.value == 1 }
    try await waitUntilUp(host)
    killShell(of: host)  // a second quick exit in a row: the guard stops
    try await Task.sleep(for: .milliseconds(500))
    #expect(announced.value == 1)
    #expect(host.shellStarts == 2)
  }
}
