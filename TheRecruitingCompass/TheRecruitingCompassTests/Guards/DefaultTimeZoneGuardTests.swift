import XCTest

/// Assigning `NSTimeZone.default`, even to put the old value back, leaves `Calendar.current` on that zone for the rest
/// of the test process, so later tests that switch zones fail in CI (UTC) yet can pass on a Mac set to Eastern time.
/// `CFTimeZoneSetDefault` does the same. Use `setenv("TZ", …)` with `NSTimeZone.resetSystemTimeZone()`.
final class DefaultTimeZoneGuardTests: XCTestCase {
  nonisolated deinit {}

  private static func pinsTheZone(_ source: String) -> Bool {
    let pattern = "NSTimeZone\\s*\\.\\s*default\\s*=(?!=)|CFTimeZoneSetDefault\\s*\\("
    return source.range(of: pattern, options: .regularExpression) != nil
  }

  private static func scan(_ folder: URL) throws -> (files: [URL], offenders: [String]) {
    let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
    let sources = enumerator.compactMap { $0 as? URL }
      .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "DefaultTimeZoneGuardTests.swift" }
    let offenders = try sources.filter { pinsTheZone(try String(contentsOf: $0, encoding: .utf8)) }
    return (sources, offenders.map(\.lastPathComponent).sorted())
  }

  func test_noTestPinsTheDefaultTimeZone() throws {
    let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let result = try Self.scan(tests)
    // Not a file count: Features/ alone holds most of the tests, so a partial scan can still look big enough.
    for folder in ["Core", "Features", "Mocks"] {
      XCTAssertTrue(
        result.files.contains { $0.path.contains("/TheRecruitingCompassTests/\(folder)/") },
        "\(folder)/ was not scanned from \(tests.path)")
    }
    XCTAssertEqual(result.offenders, [])
  }

  func test_theScan_readsFilesInEveryFolder() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let nested = root.appendingPathComponent("Features/Events")
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    let pin = "NSTimeZone.default = original"
    try pin.write(to: root.appendingPathComponent("TopTests.swift"), atomically: true, encoding: .utf8)
    for name in ["NestedTests.swift", "OtherGuardTests.swift", "MockClock.swift"] {
      try pin.write(to: nested.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }
    try "let a = 1".write(to: nested.appendingPathComponent("CleanTests.swift"), atomically: true, encoding: .utf8)

    let result = try Self.scan(root)
    XCTAssertEqual(result.files.count, 5)
    XCTAssertEqual(result.offenders, ["MockClock.swift", "NestedTests.swift", "OtherGuardTests.swift", "TopTests.swift"])
  }

  func test_theCheck_flagsAssignments_andAllowsReads() {
    XCTAssertTrue(Self.pinsTheZone("NSTimeZone.default = original"))
    XCTAssertTrue(Self.pinsTheZone("NSTimeZone.default=TimeZone.gmt"))
    XCTAssertTrue(Self.pinsTheZone("NSTimeZone\n  .default\n  = original"))
    XCTAssertTrue(Self.pinsTheZone("CFTimeZoneSetDefault(zone)"))
    XCTAssertFalse(Self.pinsTheZone("let zone = NSTimeZone.default"))
    XCTAssertFalse(Self.pinsTheZone("if NSTimeZone.default == zone {}"))
  }
}
