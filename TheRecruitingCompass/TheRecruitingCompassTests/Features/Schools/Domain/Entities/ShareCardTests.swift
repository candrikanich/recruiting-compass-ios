import XCTest
@testable import TheRecruitingCompass

final class ShareCardTests: XCTestCase {
  // MARK: kind

  func testOfferAndCommittedMapToKinds() {
    XCTAssertEqual(ShareCardKind(status: .offerReceived), .offer)
    XCTAssertEqual(ShareCardKind(status: .committed), .commitment)
    XCTAssertEqual(ShareCardKind(statusRawValue: "offer_received"), .offer)
    XCTAssertEqual(ShareCardKind(statusRawValue: "committed"), .commitment)
  }

  func testEveryOtherStatusProducesNoCard() {
    let others = SchoolStatus.allCases.filter { $0 != .offerReceived && $0 != .committed }
    XCTAssertFalse(others.isEmpty)
    for status in others {
      XCTAssertNil(ShareCardKind(status: status), "\(status) must not offer a share card")
    }
    XCTAssertNil(ShareCardKind(statusRawValue: "not-a-status"))
    XCTAssertNil(ShareCardKind(statusRawValue: ""))
  }

  func testCopyMatchesWeb() {
    XCTAssertEqual(ShareCardKind.offer.headline, "Received an offer from")
    XCTAssertEqual(ShareCardKind.commitment.headline, "Committed to")
    XCTAssertEqual(ShareCardKind.offer.sheetTitle, "Share this offer")
    XCTAssertEqual(ShareCardKind.commitment.sheetTitle, "Share this commitment")
    XCTAssertEqual(ShareCardKind.offer.entryPointCopy, "An offer! Share the news as an image.")
    XCTAssertEqual(ShareCardKind.commitment.entryPointCopy, "Committed! Share the news as an image.")
  }

  // MARK: content

  private func content(sport: String?, year: Int?) -> ShareCardContent {
    ShareCardContent(kind: .offer, schoolName: "  Ashland University ", athleteName: " Jamie Rivera ",
                     sport: sport, graduationYear: year)
  }

  func testDetailsJoinSportAndClassYear() {
    XCTAssertEqual(content(sport: "Soccer", year: 2027).details, "Soccer · Class of 2027")
  }

  func testDetailsDropMissingParts() {
    XCTAssertEqual(content(sport: "Soccer", year: nil).details, "Soccer")
    XCTAssertEqual(content(sport: nil, year: 2027).details, "Class of 2027")
    XCTAssertEqual(content(sport: "  ", year: nil).details, "")
    XCTAssertEqual(content(sport: nil, year: 0).details, "")
  }

  func testContentTrimsNames() {
    let card = content(sport: nil, year: nil)
    XCTAssertEqual(card.schoolName, "Ashland University")
    XCTAssertEqual(card.athleteName, "Jamie Rivera")
    XCTAssertEqual(card.headline, "Received an offer from")
  }

  func testInitialsSkipMinorWordsAndCapAtThree() {
    XCTAssertEqual(ShareCardContent.initials(for: "University of Texas at Austin"), "UTA")
    XCTAssertEqual(ShareCardContent.initials(for: "The Ohio State University"), "OSU")
    XCTAssertEqual(ShareCardContent.initials(for: "Texas A&M"), "TA")
    XCTAssertEqual(ShareCardContent.initials(for: "ashland"), "A")
    XCTAssertEqual(ShareCardContent.initials(for: "North Carolina State University"), "NCS")
  }

  func testInitialsFallBackToQuestionMark() {
    XCTAssertEqual(ShareCardContent.initials(for: ""), "?")
    XCTAssertEqual(ShareCardContent.initials(for: "   "), "?")
    XCTAssertEqual(ShareCardContent.initials(for: "of the"), "?")
  }

  // MARK: athlete name

  func testPlayerUsesOwnName() {
    XCTAssertEqual(
      ShareCardAthleteName.resolve(role: .player, ownName: " Jamie Rivera ", selectedAthleteName: nil),
      "Jamie Rivera")
  }

  func testParentNeverGetsOwnName() {
    XCTAssertEqual(
      ShareCardAthleteName.resolve(role: .parent, ownName: "Pat Parent", selectedAthleteName: "Jamie Rivera"),
      "Jamie Rivera")
    XCTAssertEqual(
      ShareCardAthleteName.resolve(role: .parent, ownName: "Pat Parent", selectedAthleteName: nil), "")
  }

  func testUnknownRoleNeverGetsOwnName() {
    XCTAssertEqual(
      ShareCardAthleteName.resolve(role: nil, ownName: "Pat Parent", selectedAthleteName: nil), "")
  }

  func testAthleteUserIdNeverFallsBackToParent() {
    XCTAssertEqual(ShareCardAthleteName.userId(role: .player, ownId: "me", selectedAthleteUserId: "kid"), "me")
    XCTAssertEqual(ShareCardAthleteName.userId(role: .parent, ownId: "me", selectedAthleteUserId: "kid"), "kid")
    XCTAssertNil(ShareCardAthleteName.userId(role: .parent, ownId: "me", selectedAthleteUserId: nil))
    XCTAssertNil(ShareCardAthleteName.userId(role: nil, ownId: "me", selectedAthleteUserId: nil))
  }

  // MARK: text fit

  /// Half a point-size per character, so width = chars * size / 2.
  private let measure: (String, CGFloat) -> CGFloat = { text, size in CGFloat(text.count) * size / 2 }

  func testFitKeepsOneLineAtStartSize() {
    let result = ShareCardTextFit.fit("Ashland", maxWidth: 920, start: 100, min: 60, measure: measure)
    XCTAssertEqual(result, .init(size: 100, lines: ["Ashland"]))
  }

  func testFitSplitsIntoTwoBalancedLines() {
    let name = "University of Southern California"
    let result = ShareCardTextFit.fit(name, maxWidth: 920, start: 100, min: 60, measure: measure)
    XCTAssertEqual(result.lines.count, 2)
    XCTAssertEqual(result.lines.joined(separator: " "), name)
    XCTAssertTrue(result.lines.allSatisfy { measure($0, result.size) <= 920 })
  }

  func testFitShrinksBeforeGivingUp() {
    let text = String(repeating: "abcde ", count: 7).trimmingCharacters(in: .whitespaces)
    let result = ShareCardTextFit.fit(text, maxWidth: 920, start: 100, min: 60, measure: measure)
    XCTAssertLessThan(result.size, 100)
    XCTAssertGreaterThan(result.size, 60)
    XCTAssertEqual(result.lines.count, 2)
    XCTAssertTrue(result.lines.allSatisfy { measure($0, result.size) <= 920 })
  }

  func testFitEllipsizesOverflowAtMinimum() {
    let text = Array(repeating: "Supercalifragilistic", count: 12).joined(separator: " ")
    let result = ShareCardTextFit.fit(text, maxWidth: 920, start: 100, min: 60, measure: measure)
    XCTAssertEqual(result.size, 60)
    XCTAssertLessThanOrEqual(result.lines.count, 2)
    XCTAssertTrue(result.lines.last?.hasSuffix("…") == true)
    XCTAssertTrue(result.lines.allSatisfy { measure($0, 60) <= 920 })
  }

  func testFitEllipsizesSingleUnbreakableWord() {
    let result = ShareCardTextFit.fit(String(repeating: "W", count: 200), maxWidth: 920,
                                      start: 100, min: 60, measure: measure)
    XCTAssertEqual(result.lines.count, 1)
    XCTAssertTrue(result.lines[0].hasSuffix("…"))
    XCTAssertLessThanOrEqual(measure(result.lines[0], 60), 920)
  }

  // MARK: analytics

  func testAnalyticsPropertiesAreOnlyKindAndAction() {
    let props = ShareCardAnalytics.properties(kind: .commitment, action: .download)
    XCTAssertEqual(props.count, 2)
    XCTAssertEqual(props["kind"] as? String, "commitment")
    XCTAssertEqual(props["action"] as? String, "download")
    XCTAssertEqual(ShareCardAnalytics.properties(kind: .offer, action: .share)["action"] as? String, "share")
  }
}
