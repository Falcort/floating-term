import Foundation
import Testing

/// The tag check reads the project's version from the first line of `Resources/Info.plist` that
/// matches the pattern of `.github/tsouquet-kit.json`. These tests keep that line the value of
/// `CFBundleShortVersionString`: another `x.y.z` string put before it would make a release tag be
/// checked against the wrong version. The pattern is read from the config, never repeated here, so
/// the test cannot drift from the file the tag check really uses.
struct VersionLineTests {
  /// The package root, from this file's path (not the bundle: these are not resources of the test).
  private static let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

  /// The `version` object of `.github/tsouquet-kit.json`: the file to read and the pattern.
  private static func versionConfig() throws -> (file: String, pattern: String) {
    let data = try Data(contentsOf: root.appendingPathComponent(".github/tsouquet-kit.json"))
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let version = try #require(json["version"] as? [String: String])
    return (try #require(version["file"]), try #require(version["pattern"]))
  }

  /// The first capture of the first line of `text` that matches `pattern`, as the tag check reads
  /// the version, line by line. `nil` if no line matches.
  private static func firstVersion(in text: String, pattern: String) throws -> String? {
    let regex = try NSRegularExpression(pattern: pattern)
    for line in text.components(separatedBy: .newlines) {
      let range = NSRange(line.startIndex..., in: line)
      guard let match = regex.firstMatch(in: line, range: range),
        let capture = Range(match.range(at: 1), in: line)
      else { continue }
      return String(line[capture])
    }
    return nil
  }

  private static func plistText() throws -> String {
    let (file, _) = try versionConfig()
    return try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

  /// What the app's own `CFBundleShortVersionString` says, parsed as a property list.
  private static func declaredVersion() throws -> String {
    let (file, _) = try versionConfig()
    let data = try Data(contentsOf: root.appendingPathComponent(file))
    let plist = try #require(
      try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    return try #require(plist["CFBundleShortVersionString"] as? String)
  }

  @Test func theConfigReadsTheVersionFromInfoPlist() throws {
    #expect(try Self.versionConfig().file == "Resources/Info.plist")
  }

  @Test func thePatternCompilesWithExactlyOneCaptureGroup() throws {
    let regex = try NSRegularExpression(pattern: try Self.versionConfig().pattern)
    #expect(regex.numberOfCaptureGroups == 1)
  }

  @Test func theFirstMatchingLineIsTheBundleShortVersionString() throws {
    let pattern = try Self.versionConfig().pattern
    let found = try Self.firstVersion(in: try Self.plistText(), pattern: pattern)
    #expect(found == (try Self.declaredVersion()))
    #expect(found?.split(separator: ".").count == 3)
  }

  @Test func anotherVersionStringPutBeforeItWouldBeCaught() throws {
    // The guard above must fail in this case: an x.y.z string earlier in the file is read first.
    let pattern = try Self.versionConfig().pattern
    let text = try Self.plistText()
    let before = "  <key>Other</key>\n  <string>9.9.9</string>\n"
    let marker = "  <key>CFBundleShortVersionString</key>"
    #expect(text.contains(marker))
    let changed = text.replacingOccurrences(of: marker, with: before + marker)
    let found = try Self.firstVersion(in: changed, pattern: pattern)
    #expect(found == "9.9.9")
    #expect(found != (try Self.declaredVersion()))
  }

  @Test func aStringThatIsNotThreeNumbersIsNotTakenForTheVersion() throws {
    // The plist also holds "6.0" and "26.0": two numbers, so the pattern leaves them alone.
    let pattern = try Self.versionConfig().pattern
    #expect(try Self.firstVersion(in: "  <string>6.0</string>", pattern: pattern) == nil)
    #expect(try Self.firstVersion(in: "  <string>26.0</string>", pattern: pattern) == nil)
    #expect(try Self.firstVersion(in: "  <string>1.2.3</string>", pattern: pattern) == "1.2.3")
  }
}
