import Foundation

/// How the shell is started: which program, under which name, with which environment.
/// Pure functions, so they are tested without a terminal.
enum ShellLaunch {
  /// The configured shell if there is one, else a non-empty `SHELL`, else `/bin/zsh`.
  nonisolated static func resolveShellPath(
    configured: String?, environment: [String: String]
  ) -> String {
    if let configured { return configured }
    if let shell = environment["SHELL"], !shell.isEmpty { return shell }
    return "/bin/zsh"
  }

  /// The `argv[0]` of a login shell: a dash followed by the shell's name, for example `-zsh`.
  nonisolated static func loginExecName(forShell path: String) -> String {
    "-" + (path as NSString).lastPathComponent
  }

  /// The child's environment as `KEY=VALUE` strings: the inherited one, with `TERM` and
  /// `COLORTERM` forced, and `LANG` kept when set, else built from the locale (as Terminal.app
  /// does) or taken from `Config.fallbackLang`.
  nonisolated static func childEnvironment(
    from inherited: [String: String], locale: Locale
  ) -> [String] {
    var environment = inherited
    environment["TERM"] = "xterm-256color"
    environment["COLORTERM"] = "truecolor"
    if (environment["LANG"] ?? "").isEmpty {
      environment["LANG"] = lang(for: locale)
    }
    return environment.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
  }

  /// `<language>_<region>.UTF-8`, or `Config.fallbackLang` when the locale lacks either part.
  private nonisolated static func lang(for locale: Locale) -> String {
    guard let language = locale.language.languageCode?.identifier,
      let region = locale.region?.identifier
    else { return Config.fallbackLang }
    return "\(language)_\(region).UTF-8"
  }
}
