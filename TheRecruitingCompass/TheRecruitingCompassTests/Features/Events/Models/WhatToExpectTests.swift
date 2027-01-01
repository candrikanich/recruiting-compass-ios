import CryptoKit
import XCTest
@testable import TheRecruitingCompass

final class WhatToExpectTests: XCTestCase {
  nonisolated deinit {}

  private func guide(_ sport: String?) throws -> WhatToExpect.Guide {
    try XCTUnwrap(WhatToExpect.guide(forEventType: "showcase", sport: sport), "what-to-expect.json is missing or broken")
  }

  private func copy(_ parts: [WhatToExpect.Part]) -> String {
    parts.map { "\($0.title): \($0.text)" }.joined(separator: "\n")
  }

  func test_baseball_getsItsOwnVersion_howeverItWasTyped() throws {
    for sport in ["Baseball", " baseball "] {
      let guide = try guide(sport)
      XCTAssertEqual(guide.sport, "Baseball")
      for part in ["Check-in", "Warm-up", "60-yard dash", "Throwing and fielding", "exit velocity", "Game play"] {
        XCTAssertTrue(copy(guide.parts).contains(part), part)
      }
    }
  }

  func test_otherSports_getTheGeneralVersion_withNoBaseballWording() throws {
    let baseballWords = #"(?i)baseball|\bbats?\b|batting|exit velocity|60-yard|bullpen|pitch|catcher|infield|outfield|ground ball|inning"#
    for sport in ["Swimming", "Softball", nil] {
      let guide = try guide(sport)
      XCTAssertNil(guide.sport)
      XCTAssertNil(copy(guide.parts).range(of: baseballWords, options: .regularExpression), sport ?? "no sport")
    }
  }

  func test_everyVersion_saysFormatsVary() throws {
    for sport in ["Baseball", "Swimming"] {
      let note = try guide(sport).formatNote
      XCTAssertTrue(note.contains("Every event runs a little differently"), note)
      XCTAssertTrue(note.contains("organizer"), note)
    }
  }

  func test_campsAndShowcasesOnly() {
    XCTAssertEqual(
      EventType.allCases.filter { WhatToExpect.guide(forEventType: $0.rawValue, sport: nil) != nil }, [.showcase, .camp])
  }

  func test_everySportNamed_isOneTheAppHas_andItsPartsAreUnique() throws {
    let content = try XCTUnwrap(WhatToExpect.content)
    for (sport, parts) in content.sports {
      XCTAssertTrue(OnboardingConstants.commonSports.contains(sport), sport)
      XCTAssertEqual(Set(parts.map(\.title)).count, parts.count, sport)
    }
    XCTAssertEqual(Set(content.general.map(\.title)).count, content.general.count)
  }

  /// Web's `whatToExpect.spec.ts` pins the same fingerprint. If this fails, the two copies differ: copy web's
  /// `content/what-to-expect/events.json` here and use its new fingerprint.
  func test_file_isAnExactCopyOfWebs() throws {
    let url = try XCTUnwrap(Bundle.main.url(forResource: "what-to-expect", withExtension: "json"))
    let fingerprint = SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    XCTAssertEqual(fingerprint, "a8baa4c55bac594ec828c331a865e6c847fe4b98850d88ce8a2c1c28f06d3f6e")
  }
}
