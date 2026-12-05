import Testing

@testable import GlassTerm

struct TerminalPanelActionsTests {
  @Test func withNoScreenNothingIsDone() {
    #expect(TerminalPanel.actions(hasScreen: false, shellStarted: false, showing: false).isEmpty)
    #expect(TerminalPanel.actions(hasScreen: false, shellStarted: false, showing: true).isEmpty)
    #expect(TerminalPanel.actions(hasScreen: false, shellStarted: true, showing: true).isEmpty)
  }

  @Test func launchWithAScreenPositionsAndStartsTheShellButStaysHidden() {
    #expect(
      TerminalPanel.actions(hasScreen: true, shellStarted: false, showing: false)
        == [.position, .startShell])
  }

  @Test func theFirstShowWithAScreenStartsTheShellOnceBeforeShowing() {
    #expect(
      TerminalPanel.actions(hasScreen: true, shellStarted: false, showing: true)
        == [.position, .startShell, .orderFront])
  }

  @Test func laterShowsDoNotStartAnotherShell() {
    #expect(
      TerminalPanel.actions(hasScreen: true, shellStarted: true, showing: true)
        == [.position, .orderFront])
    #expect(
      TerminalPanel.actions(hasScreen: true, shellStarted: true, showing: false) == [.position])
  }
}
