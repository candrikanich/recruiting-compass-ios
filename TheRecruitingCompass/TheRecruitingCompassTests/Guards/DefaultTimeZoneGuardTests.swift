import XCTest

/// Assigning `NSTimeZone.default`, even to put the old value back, leaves `Calendar.current` on that zone for the rest
/// of the test process, so later tests that switch zones fail in CI (UTC) yet can pass on a Mac set to Eastern time.
/// Use `setenv("TZ", …)` with `NSTimeZone.resetSystemTimeZone()`.
final class DefaultTimeZoneGuardTests: XCTestCase {
  nonisolated deinit {}

  private static func pinsTheZone(_ source: String) -> Bool {
    source.range(of: "NSTimeZone\\s*\\.\\s*default\\s*=(?!=)", options: .regularExpression) != nil
  }

  func test_noTestPinsTheDefaultTimeZone() throws {
    let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil))
    let sources = enumerator.compactMap { $0 as? URL }
      .filter { $0.pathExtension == "swift" && $0.path != #filePath }
    XCTAssertFalse(sources.isEmpty, "No test sources found at \(tests.path)")

    let offenders = try sources.filter { Self.pinsTheZone(try String(contentsOf: $0, encoding: .utf8)) }
    XCTAssertEqual(offenders.map(\.lastPathComponent), [])
  }

  func test_theCheck_flagsAssignments_andAllowsReads() {
    XCTAssertTrue(Self.pinsTheZone("NSTimeZone.default = original"))
    XCTAssertTrue(Self.pinsTheZone("NSTimeZone.default=TimeZone.gmt"))
    XCTAssertFalse(Self.pinsTheZone("let zone = NSTimeZone.default"))
    XCTAssertFalse(Self.pinsTheZone("if NSTimeZone.default == zone {}"))
  }
}
