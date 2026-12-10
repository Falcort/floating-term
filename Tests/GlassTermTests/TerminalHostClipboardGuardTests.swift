import AppKit
import Testing

@testable import GlassTerm

/// The clipboard guard test that runs a real `/bin/sh`. It belongs to `TerminalHostTests`, which is
/// serialized: forking several shells at once slows the main actor, and a restart can then miss
/// the wait.
extension TerminalHostTests {
  /// The guard is the view's `terminalDelegate` after setup, and still is after the shell has
  /// died and the host has started another one (a real `/bin/sh`, killed for real).
  @Test func theGuardStaysInstalledAfterSetupAndAfterARestart() async throws {
    let host = makeHost()
    #expect(host.view.terminalDelegate === host.clipboardGuard)

    host.startShell()
    #expect(host.shellStarts == 1)
    try await waitUntilUp(host)
    killShell(of: host)  // an interactive shell ignores SIGTERM: kill it
    try await wait { host.shellStarts >= 2 }
    #expect(host.shellStarts == 2)
    #expect(host.view.terminalDelegate === host.clipboardGuard)

    host.view.processDelegate = nil  // no further restart: end the test's shell
    killShell(of: host)
  }
}
