import AppKit
import Testing

@testable import GlassTerm

/// These tests run a real `/bin/sh` under the host and kill it for real. An interactive shell
/// ignores SIGTERM, hence SIGKILL. They are `async` and sleep so that the main queue can run,
/// which is where the termination is delivered.
@MainActor
struct TerminalHostTests {
  private final class Counter {
    var value = 0
  }

  private func makeHost() -> TerminalHost {
    let host = TerminalHost(shellPath: "/bin/sh")
    host.view.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
    return host
  }

  private func killShell(of host: TerminalHost) {
    let pid = host.view.process.shellPid
    if pid > 1 { kill(pid, SIGKILL) }
  }

  private func wait(until condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(5)
    while !condition() && Date() < deadline {
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  @Test func aRestartedShellIsAnnounced() async throws {
    let host = makeHost()
    let announced = Counter()
    host.onShellRestarted = { announced.value += 1 }
    host.startShell()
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
    killShell(of: host)  // a quick exit: restarted, and announced
    try await wait { announced.value == 1 }
    killShell(of: host)  // a second quick exit in a row: the guard stops
    try await Task.sleep(for: .milliseconds(500))
    #expect(announced.value == 1)
    #expect(host.shellStarts == 2)
  }
}
