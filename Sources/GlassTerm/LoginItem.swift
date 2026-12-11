import Foundation
import ServiceManagement

/// What the system says about GlassTerm as a login item (`SMAppService.Status`).
enum LoginItemStatus: Equatable {
  case notRegistered, enabled, requiresApproval, notFound

  /// The status in words, for the line that names it.
  var label: String {
    switch self {
    case .notRegistered: "not registered"
    case .enabled: "enabled"
    case .requiresApproval: "requires approval"
    case .notFound: "not found"
    }
  }
}

/// The login-item service, behind a protocol so that tests use a fake: the real one would add the
/// test runner to the user's login items.
protocol LoginItemService {
  var status: LoginItemStatus { get }
  func register() throws
  func unregister() throws
}

/// `SMAppService.mainApp`: the only way GlassTerm touches the login items. No LaunchAgent plist
/// is written by hand.
struct MainAppLoginItem: LoginItemService {
  var status: LoginItemStatus {
    switch SMAppService.mainApp.status {
    case .notRegistered: .notRegistered
    case .enabled: .enabled
    case .requiresApproval: .requiresApproval
    case .notFound: .notFound
    @unknown default: .notFound
    }
  }

  func register() throws { try SMAppService.mainApp.register() }
  func unregister() throws { try SMAppService.mainApp.unregister() }
}

/// Adds GlassTerm to the login items at its first launch, once, and removes it when
/// `Config.launchAtLogin` is off. Only the installed app does anything.
enum LoginItem {
  /// The bundle identifier of the installed app (`Resources/Info.plist`).
  static let bundleIdentifier = "local.glassterm"

  /// The key, in the app's own defaults domain, of the flag "the first-launch registration was
  /// done". It is what lets the user's removal of the item in System Settings stand.
  static let flagKey = "loginItemFirstLaunchDone"

  /// Whether this is the installed app: the bundle `local.glassterm`, a `.app`, sitting directly
  /// in `~/Applications` or `/Applications` (paths standardized, symlinks resolved).
  /// `scripts/build-app.sh` also leaves `.build/GlassTerm.app` with the same `Info.plist`:
  /// registering that copy would leave a dead entry once `.build` is cleaned.
  static func isInstalledApp(bundleIdentifier: String?, bundleURL: URL, home: URL) -> Bool {
    guard bundleIdentifier == Self.bundleIdentifier, bundleURL.pathExtension == "app" else {
      return false
    }
    func path(_ url: URL) -> String { url.resolvingSymlinksInPath().standardizedFileURL.path }
    let folders = [
      home.appendingPathComponent("Applications", isDirectory: true),
      URL(fileURLWithPath: "/Applications", isDirectory: true),
    ]
    return folders.map(path).contains(path(bundleURL.deletingLastPathComponent()))
  }

  enum Step: Equatable {
    case register, unregister, setFlag, clearFlag
  }

  /// What to do, in order. Nothing, ever, unless this is the installed app.
  ///
  /// With `launchAtLogin` on and the flag not set (the first launch): register if the item is not
  /// there, then set the flag; with the item already enabled or awaiting approval, only set the
  /// flag. `.notFound` counts as "not there": the installed app that was never registered reads it
  /// (the header says only "an error occurred and no such service could be found"), so only
  /// `register()` and the status after it can tell. With the flag set, nothing: the user's choice
  /// in System Settings wins. With it off:
  /// unregister an item that is still listed (`.enabled`, or `.requiresApproval`, which is listed
  /// but not allowed to run), and clear the flag, so that going back to on registers again.
  static func steps(
    launchAtLogin: Bool, flagSet: Bool, status: LoginItemStatus, bundleIdentifier: String?,
    bundleURL: URL, home: URL
  ) -> [Step] {
    guard
      isInstalledApp(bundleIdentifier: bundleIdentifier, bundleURL: bundleURL, home: home)
    else { return [] }
    if launchAtLogin {
      if flagSet { return [] }
      switch status {
      case .notRegistered, .notFound: return [.register, .setFlag]
      case .enabled, .requiresApproval: return [.setFlag]
      }
    }
    switch status {
    case .enabled, .requiresApproval: return [.unregister, .clearFlag]
    case .notRegistered, .notFound: return [.clearFlag]
    }
  }

  /// Runs `steps` and returns the line to add to the terminal's startup message when something
  /// failed (the error code only, never the message) or needs the user, else `nil`. A failure stops
  /// there, and the flag is not changed, so that the next launch tries again.
  ///
  /// A `register()` that returns without an error is confirmed by the status read right after it:
  /// `.enabled` is done; `.requiresApproval` is done too, with a line asking for the user's OK in
  /// System Settings (the item is listed, not yet allowed to run); `.notRegistered` and `.notFound`
  /// are a failure, with a line that says the register returned without an error and names the
  /// status that stayed (`unconfirmedLine`): no error code, and not mistaken for one.
  ///
  /// Two errors mean the job is already done and count as success: already registered, on
  /// register, and job not found, on unregister.
  /// The SDK headers give these codes but not the error's domain, so the code alone could be
  /// another domain's error (POSIX `ENOMEM`, `ENXIO`) and would set or clear the flag with the
  /// item in another state: the status, read again right after, must confirm it (enabled or
  /// awaiting approval after "already registered", not registered after "job not found").
  static func apply(
    launchAtLogin: Bool, service: LoginItemService, defaults: UserDefaults,
    bundleIdentifier: String?, bundleURL: URL, home: URL
  ) -> String? {
    let steps = steps(
      launchAtLogin: launchAtLogin, flagSet: defaults.bool(forKey: flagKey),
      status: service.status, bundleIdentifier: bundleIdentifier, bundleURL: bundleURL, home: home)
    var notice: String?
    for step in steps {
      switch step {
      case .register:
        do {
          try service.register()
          switch service.status {
          case .enabled: break
          case .requiresApproval: notice = approvalLine
          case let status:
            return unconfirmedLine(status)
          }
        } catch {
          let code = (error as NSError).code
          let status = service.status  // read once, after the error
          if code == kSMErrorAlreadyRegistered, status == .enabled || status == .requiresApproval {
            continue
          }
          return "Couldn't add GlassTerm to the login items (error \(code)).\r\n"
        }
      case .unregister:
        do {
          try service.unregister()
        } catch {
          let code = (error as NSError).code
          let status = service.status  // read once, after the error
          if code == kSMErrorJobNotFound, status == .notRegistered { continue }
          return "Couldn't remove GlassTerm from the login items (error \(code)).\r\n"
        }
      case .setFlag: defaults.set(true, forKey: flagKey)
      case .clearFlag: defaults.removeObject(forKey: flagKey)
      }
    }
    return notice
  }

  /// The line for a register that returned without an error while the status stayed `status`
  /// (`.notRegistered` or `.notFound`). It says so, so that it can't be mistaken for an error-code
  /// line, nor for a "nothing was tried" report: the register did run.
  static func unconfirmedLine(_ status: LoginItemStatus) -> String {
    "Couldn't add GlassTerm to the login items: the register returned no error, "
      + "but the status is still \(status.label).\r\n"
  }

  /// The line for an item that is listed but not yet allowed to run. It doesn't start with
  /// "Couldn't": nothing failed, the user has one thing to do.
  static let approvalLine =
    "GlassTerm needs your OK to open at login: turn it on in System Settings › General › "
    + "Login Items & Extensions.\r\n"
}
