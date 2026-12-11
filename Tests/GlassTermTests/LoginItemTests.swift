import Foundation
import ServiceManagement
import Testing

@testable import GlassTerm

/// The login item at first launch. Never the real `SMAppService`, which would add the test runner to
/// the user's login items, and never the real `local.glassterm` defaults domain.
struct LoginItemTests {
  private let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
  private let installed = URL(fileURLWithPath: "/Users/someone/Applications/GlassTerm.app")
  private let id = "local.glassterm"

  /// A login-item service that does nothing but remember what it was asked.
  private final class FakeService: LoginItemService {
    var status: LoginItemStatus
    var registerError: Error?
    var unregisterError: Error?
    /// The status once a call has failed, as the system's would be after the error.
    var statusAfterFailure: LoginItemStatus?
    /// The status once a register has returned without an error: the system doesn't always say
    /// `.enabled` (it can ask for approval, or still not find the service).
    var statusAfterRegister: LoginItemStatus = .enabled
    private(set) var registers = 0
    private(set) var unregisters = 0

    init(_ status: LoginItemStatus) { self.status = status }

    func register() throws {
      registers += 1
      if let registerError {
        if let statusAfterFailure { status = statusAfterFailure }
        throw registerError
      }
      status = statusAfterRegister
    }

    func unregister() throws {
      unregisters += 1
      if let unregisterError {
        if let statusAfterFailure { status = statusAfterFailure }
        throw unregisterError
      }
      status = .notRegistered
    }
  }

  /// A uniquely named defaults domain, removed at the end of `body`.
  private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let name = "glassterm-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    try body(defaults)
  }

  private func steps(
    _ launch: Bool, flag: Bool = false, _ status: LoginItemStatus, url: URL? = nil,
    identifier: String? = "local.glassterm"
  ) -> [LoginItem.Step] {
    LoginItem.steps(
      launchAtLogin: launch, flagSet: flag, status: status, bundleIdentifier: identifier,
      bundleURL: url ?? installed, home: home)
  }

  private func apply(
    _ launch: Bool, _ service: FakeService, _ defaults: UserDefaults, url: URL? = nil
  ) -> String? {
    LoginItem.apply(
      launchAtLogin: launch, service: service, defaults: defaults, bundleIdentifier: id,
      bundleURL: url ?? installed, home: home)
  }

  private func error(_ code: Int) -> NSError {
    NSError(
      domain: "test", code: code,
      userInfo: [NSLocalizedDescriptionKey: "a message that must not be shown"])
  }

  // MARK: The installed app

  @Test func onlyTheAppInTheApplicationsFolderOfTheUserOrTheSystemIsInstalled() {
    func installed(_ path: String, id: String? = "local.glassterm") -> Bool {
      LoginItem.isInstalledApp(
        bundleIdentifier: id, bundleURL: URL(fileURLWithPath: path), home: home)
    }
    #expect(installed("/Users/someone/Applications/GlassTerm.app"))
    #expect(installed("/Applications/GlassTerm.app"))
    // The copy that `scripts/build-app.sh` leaves, with the same Info.plist: never registered.
    #expect(!installed("/Users/someone/git/floating-term/.build/GlassTerm.app"))
    #expect(!installed("/Users/someone/Applications/Sub/GlassTerm.app"))  // not directly in it
    #expect(!installed("/Users/someone/Downloads/GlassTerm.app"))
    #expect(!installed("/Users/someone/Applications/GlassTerm"))  // not a .app
    #expect(!installed("/Users/someone/git/floating-term/.build/release/GlassTerm"))  // swift run
    #expect(!installed("/Applications/GlassTerm.app", id: "com.other.app"))
    #expect(!installed("/Applications/GlassTerm.app", id: nil))  // a bare binary has none
    #expect(!installed("/Users/other/Applications/GlassTerm.app"))  // another user's folder
  }

  @Test func theIdentifierIsTheOneInInfoPlist() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
    let plist = try #require(
      try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    #expect(plist["CFBundleIdentifier"] as? String == LoginItem.bundleIdentifier)
  }

  // MARK: The decision

  @Test func aBundleThatIsNotTheInstalledAppNeverDoesAnything() {
    let build = URL(fileURLWithPath: "/Users/someone/git/floating-term/.build/GlassTerm.app")
    for launch in [true, false] {
      for flag in [true, false] {
        for status in [LoginItemStatus.notRegistered, .enabled, .requiresApproval, .notFound] {
          #expect(steps(launch, flag: flag, status, url: build) == [])
          #expect(steps(launch, flag: flag, status, identifier: nil) == [])
        }
      }
    }
  }

  @Test func theFirstLaunchRegistersThenSetsTheFlag() {
    #expect(steps(true, .notRegistered) == [.register, .setFlag])
  }

  /// The installed app that was never registered reads `.notFound` on the user's Mac (the header
  /// says only "an error occurred and no such service could be found"): it must be registered.
  @Test func aFirstLaunchReadingNotFoundRegistersToo() {
    #expect(steps(true, .notFound) == [.register, .setFlag])
  }

  @Test func anItemThatIsAlreadyThereOnlySetsTheFlag() {
    #expect(steps(true, .enabled) == [.setFlag])
    #expect(steps(true, .requiresApproval) == [.setFlag])
  }

  @Test func onceTheFlagIsSetTheUsersChoiceWins() {
    for status in [LoginItemStatus.notRegistered, .enabled, .requiresApproval, .notFound] {
      #expect(steps(true, flag: true, status) == [])
    }
  }

  @Test func offUnregistersAListedItemAndClearsTheFlag() {
    #expect(steps(false, .enabled) == [.unregister, .clearFlag])
    // Awaiting approval is still listed, only not allowed to run.
    #expect(steps(false, .requiresApproval) == [.unregister, .clearFlag])
  }

  @Test func offAlwaysClearsTheFlagSoThatGoingBackToOnRegistersAgain() {
    #expect(steps(false, .notRegistered) == [.clearFlag])
    #expect(steps(false, .notFound) == [.clearFlag])
    #expect(steps(false, flag: true, .notRegistered) == [.clearFlag])
  }

  // MARK: Running it

  @Test func theFirstLaunchRegistersAndSetsTheFlagOnce() {
    withDefaults { defaults in
      let service = FakeService(.notRegistered)
      #expect(apply(true, service, defaults) == nil)
      #expect(service.registers == 1)
      #expect(defaults.bool(forKey: LoginItem.flagKey))
      // The user removes it in System Settings: the next launch leaves it alone.
      service.status = .notRegistered
      #expect(apply(true, service, defaults) == nil)
      #expect(service.registers == 1)
    }
  }

  @Test func anItemAlreadyEnabledOrAwaitingApprovalIsNotRegisteredAgain() {
    for status in [LoginItemStatus.enabled, .requiresApproval] {
      withDefaults { defaults in
        let service = FakeService(status)
        #expect(apply(true, service, defaults) == nil)
        #expect(service.registers == 0)
        #expect(defaults.bool(forKey: LoginItem.flagKey))
      }
    }
  }

  @Test func aFailedRegistrationShowsOnlyTheCodeAndLeavesTheFlagForTheNextLaunch() {
    withDefaults { defaults in
      let service = FakeService(.notRegistered)
      service.registerError = error(kSMErrorInvalidSignature)
      let line = apply(true, service, defaults)
      #expect(
        line == "Couldn't add GlassTerm to the login items (error \(kSMErrorInvalidSignature)).\r\n"
      )
      #expect(line?.contains("must not be shown") == false)
      #expect(!defaults.bool(forKey: LoginItem.flagKey))
      // The next launch tries again.
      service.registerError = nil
      #expect(apply(true, service, defaults) == nil)
      #expect(defaults.bool(forKey: LoginItem.flagKey))
      #expect(service.registers == 2)
    }
  }

  @Test func anItemThatIsAlreadyRegisteredCountsAsDoneWhenTheStatusConfirmsIt() {
    for confirmed in [LoginItemStatus.enabled, .requiresApproval] {
      withDefaults { defaults in
        let service = FakeService(.notRegistered)
        service.registerError = error(kSMErrorAlreadyRegistered)
        service.statusAfterFailure = confirmed  // the status read again says it is there
        #expect(apply(true, service, defaults) == nil)  // no error line at every launch
        #expect(defaults.bool(forKey: LoginItem.flagKey))
      }
    }
  }

  @Test func anAlreadyRegisteredErrorThatTheStatusDoesNotConfirmIsARealFailure() {
    // The code alone could be another domain's error: POSIX ENOMEM is 12, as the SDK's constant.
    let errors = [
      error(kSMErrorAlreadyRegistered),
      NSError(domain: NSPOSIXErrorDomain, code: Int(ENOMEM)),
    ]
    for failure in errors {
      for unconfirmed in [LoginItemStatus.notRegistered, .notFound] {
        withDefaults { defaults in
          let service = FakeService(.notRegistered)
          service.registerError = failure
          service.statusAfterFailure = unconfirmed
          let line = apply(true, service, defaults)
          #expect(line == "Couldn't add GlassTerm to the login items (error \(failure.code)).\r\n")
          #expect(!defaults.bool(forKey: LoginItem.flagKey))  // the next launch tries again
        }
      }
    }
  }

  // MARK: A register is confirmed by the status read right after it

  @Test func aFirstLaunchReadingNotFoundRegistersAndSetsTheFlagWhenTheStatusSaysEnabled() {
    withDefaults { defaults in
      let service = FakeService(.notFound)  // before the register
      service.statusAfterRegister = .enabled  // after it
      #expect(apply(true, service, defaults) == nil)  // no line
      #expect(service.registers == 1)
      #expect(defaults.bool(forKey: LoginItem.flagKey))
    }
  }

  @Test func aRegisterThatLeavesTheItemAwaitingApprovalSetsTheFlagAndAsksForTheOK() {
    for before in [LoginItemStatus.notRegistered, .notFound] {
      withDefaults { defaults in
        let service = FakeService(before)
        service.statusAfterRegister = .requiresApproval
        let line = apply(true, service, defaults)
        #expect(
          line
            == "GlassTerm needs your OK to open at login: turn it on in System Settings › General › "
            + "Login Items & Extensions.\r\n")
        #expect(line?.hasPrefix("Couldn't") == false)  // nothing failed
        #expect(service.registers == 1)
        #expect(defaults.bool(forKey: LoginItem.flagKey))
      }
    }
  }

  @Test func aRegisterThatReturnsWithNothingThereIsAFailureNamingTheStatus() {
    let lines: [(LoginItemStatus, String)] = [
      (
        .notRegistered,
        "Couldn't add GlassTerm to the login items: the register returned no error, "
          + "but the status is still not registered.\r\n"
      ),
      (
        .notFound,
        "Couldn't add GlassTerm to the login items: the register returned no error, "
          + "but the status is still not found.\r\n"
      ),
    ]
    for before in [LoginItemStatus.notRegistered, .notFound] {
      for (after, expected) in lines {
        withDefaults { defaults in
          let service = FakeService(before)
          service.statusAfterRegister = after
          let line = apply(true, service, defaults)
          #expect(line == expected)
          // Not an error-code line, and not the old "report only" line: the register did run.
          #expect(line?.contains("(error") == false)
          #expect(line?.contains("(status:") == false)
          #expect(service.registers == 1)
          #expect(!defaults.bool(forKey: LoginItem.flagKey))  // the next launch tries again
          // The next launch does try again, and this time the status confirms it.
          service.statusAfterRegister = .enabled
          #expect(apply(true, service, defaults) == nil)
          #expect(service.registers == 2)
          #expect(defaults.bool(forKey: LoginItem.flagKey))
        }
      }
    }
  }

  @Test func anItemAwaitingApprovalBeforeTheFirstLaunchOnlySetsTheFlagWithNoLine() {
    // Nothing is registered, so nothing is confirmed, and there is no line.
    withDefaults { defaults in
      let service = FakeService(.requiresApproval)
      #expect(apply(true, service, defaults) == nil)
      #expect(service.registers == 0)
      #expect(defaults.bool(forKey: LoginItem.flagKey))
    }
  }

  @Test func offRemovesTheItemAndClearsTheFlag() {
    for status in [LoginItemStatus.enabled, .requiresApproval] {
      withDefaults { defaults in
        defaults.set(true, forKey: LoginItem.flagKey)
        let service = FakeService(status)
        #expect(apply(false, service, defaults) == nil)
        #expect(service.unregisters == 1)
        #expect(!defaults.bool(forKey: LoginItem.flagKey))
        // Going back to on registers again.
        #expect(apply(true, service, defaults) == nil)
        #expect(service.registers == 1)
      }
    }
  }

  @Test func offWithNothingThereOnlyClearsTheFlag() {
    withDefaults { defaults in
      defaults.set(true, forKey: LoginItem.flagKey)
      let service = FakeService(.notRegistered)
      #expect(apply(false, service, defaults) == nil)
      #expect(service.unregisters == 0)
      #expect(!defaults.bool(forKey: LoginItem.flagKey))
    }
  }

  @Test func anItemThatIsAlreadyGoneCountsAsDoneWhenRemovingIfTheStatusConfirmsIt() {
    withDefaults { defaults in
      defaults.set(true, forKey: LoginItem.flagKey)
      let service = FakeService(.enabled)
      service.unregisterError = error(kSMErrorJobNotFound)
      service.statusAfterFailure = .notRegistered  // the status read again says it is gone
      #expect(apply(false, service, defaults) == nil)
      #expect(!defaults.bool(forKey: LoginItem.flagKey))
    }
  }

  @Test func aJobNotFoundErrorThatTheStatusDoesNotConfirmIsARealFailure() {
    // POSIX ENXIO is 6, as the SDK's constant: another domain's error, with the item still there.
    let errors = [
      error(kSMErrorJobNotFound),
      NSError(domain: NSPOSIXErrorDomain, code: Int(ENXIO)),
    ]
    for failure in errors {
      // Only `.notRegistered` confirms it: the item still listed, or not found, is a failure.
      for unconfirmed in [LoginItemStatus.enabled, .requiresApproval, .notFound] {
        withDefaults { defaults in
          defaults.set(true, forKey: LoginItem.flagKey)
          let service = FakeService(.enabled)  // listed, so it is unregistered
          service.unregisterError = failure
          service.statusAfterFailure = unconfirmed  // what the status reads after the error
          let line = apply(false, service, defaults)
          #expect(
            line == "Couldn't remove GlassTerm from the login items (error \(failure.code)).\r\n")
          #expect(defaults.bool(forKey: LoginItem.flagKey))  // unchanged
        }
      }
    }
  }

  @Test func aFailedRemovalShowsOnlyTheCodeAndChangesNothing() {
    withDefaults { defaults in
      defaults.set(true, forKey: LoginItem.flagKey)
      let service = FakeService(.enabled)
      service.unregisterError = error(kSMErrorInternalFailure)
      let line = apply(false, service, defaults)
      #expect(
        line
          == "Couldn't remove GlassTerm from the login items (error \(kSMErrorInternalFailure)).\r\n"
      )
      #expect(line?.contains("must not be shown") == false)
      #expect(defaults.bool(forKey: LoginItem.flagKey))
    }
  }

  @Test func aBundleThatIsNotTheInstalledAppTouchesNeitherTheServiceNorTheDefaults() {
    let build = URL(fileURLWithPath: "/Users/someone/git/floating-term/.build/GlassTerm.app")
    for launch in [true, false] {
      withDefaults { defaults in
        let service = FakeService(.enabled)
        service.status = launch ? .notRegistered : .enabled
        #expect(apply(launch, service, defaults, url: build) == nil)
        #expect(service.registers == 0 && service.unregisters == 0)
        #expect(defaults.dictionaryRepresentation().keys.contains(LoginItem.flagKey) == false)
      }
    }
  }
}
