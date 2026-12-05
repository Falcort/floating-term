import Foundation
import Testing

@testable import GlassTerm

struct ShellLaunchTests {
  // MARK: resolveShellPath

  @Test func configuredShellWins() {
    let path = ShellLaunch.resolveShellPath(
      configured: "/opt/homebrew/bin/fish", environment: ["SHELL": "/bin/bash"])
    #expect(path == "/opt/homebrew/bin/fish")
  }

  @Test func shellVariableIsUsedWhenNothingIsConfigured() {
    let path = ShellLaunch.resolveShellPath(
      configured: nil, environment: ["SHELL": "/bin/bash"])
    #expect(path == "/bin/bash")
  }

  @Test func emptyOrMissingShellVariableFallsBackToZsh() {
    #expect(ShellLaunch.resolveShellPath(configured: nil, environment: ["SHELL": ""]) == "/bin/zsh")
    #expect(ShellLaunch.resolveShellPath(configured: nil, environment: [:]) == "/bin/zsh")
  }

  // MARK: loginExecName

  @Test func loginNameIsADashAndTheShellName() {
    #expect(ShellLaunch.loginExecName(forShell: "/bin/zsh") == "-zsh")
    #expect(ShellLaunch.loginExecName(forShell: "/usr/local/bin/fish") == "-fish")
  }

  // MARK: childEnvironment

  /// The environment as a dictionary. Tests assert on single values, and never print the whole.
  private func environment(
    _ inherited: [String: String], locale: Locale = Locale(identifier: "en_US")
  ) -> [String: String] {
    let lines = ShellLaunch.childEnvironment(from: inherited, locale: locale)
    return Dictionary(
      uniqueKeysWithValues: lines.map { line in
        let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        return (String(parts[0]), String(parts[1]))
      })
  }

  @Test func termAndColortermAreForced() {
    let result = environment(["TERM": "dumb", "COLORTERM": "no", "LANG": "en_US.UTF-8"])
    #expect(result["TERM"] == "xterm-256color")
    #expect(result["COLORTERM"] == "truecolor")
  }

  @Test func anExistingLangIsKept() {
    let result = environment(["LANG": "de_DE.ISO8859-1"], locale: Locale(identifier: "fr_FR"))
    #expect(result["LANG"] == "de_DE.ISO8859-1")
  }

  @Test func anEmptyOrMissingLangIsDerivedFromTheLocale() {
    let french = Locale(identifier: "fr_FR")
    #expect(environment([:], locale: french)["LANG"] == "fr_FR.UTF-8")
    #expect(environment(["LANG": ""], locale: french)["LANG"] == "fr_FR.UTF-8")
  }

  @Test func theFallbackLangIsUsedWhenTheLocaleHasNoRegion() {
    let result = environment([:], locale: Locale(identifier: "en"))
    #expect(result["LANG"] == Config.fallbackLang)
  }

  @Test func otherVariablesArePreserved() {
    let result = environment(["PATH": "/test/bin", "CUSTOM": "a=b"])
    #expect(result["PATH"] == "/test/bin")
    #expect(result["CUSTOM"] == "a=b")
    // Only TERM, COLORTERM and LANG were added.
    #expect(result.count == 5)
  }
}
