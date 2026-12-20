import XCTest
@testable import TheRecruitingCompass

final class TemplateContextBuilderTests: XCTestCase {
  private let now = ISO8601DateFormatter().date(from: "2026-08-14T00:00:00Z")!

  func test_derivesSportPositionFromOrderedPositions() {
    // Coach-facing: entered ordered positions[] → "SS/2B" abbreviated.
    let d = TemplateContextBuilder.buildDerived(
      prefs: ["primary_sport": "Baseball", "primary_position": "Utility"],
      positions: ["Shortstop", "Second Base"],
      metrics: [], events: [], profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: 2027, now: now)
    XCTAssertEqual(d["sport"], "Baseball")
    XCTAssertEqual(d["position"], "SS/2B")
    XCTAssertEqual(d["positionSecondary"], "2B")
  }

  func test_positionFallsBackToPrimaryPositionWhenNoArray() {
    let d = TemplateContextBuilder.buildDerived(
      prefs: ["primary_sport": "Baseball", "primary_position": "Shortstop"],
      positions: [],
      metrics: [], events: [], profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: 2027, now: now)
    XCTAssertEqual(d["position"], "SS")
    XCTAssertNil(d["positionSecondary"])
  }

  func test_profileAndTranscriptAndVideoLinks() {
    let d = TemplateContextBuilder.buildDerived(
      prefs: [:], positions: [], metrics: [], events: [], profileSlug: "jordan-lee",
      transcriptURL: "https://x/tr.pdf", videoPrimaryURL: "https://x/film",
      gradYear: nil, now: now)
    XCTAssertEqual(d["profileLink"], "https://myrecruitingcompass.com/p/jordan-lee")
    XCTAssertEqual(d["transcriptLink"], "https://x/tr.pdf")
    XCTAssertEqual(d["videoLink"], "https://x/film")
  }

  // {{profileLink}} must never point at an unpublished profile (web#1320 deriveLinks parity).
  func test_publishedSlug_unpublishedProfileYieldsNoSlug() {
    XCTAssertNil(TemplateContextBuilder.publishedSlug(vanity: "jordan-lee", hash: "ab12cd", isPublished: false))
    XCTAssertNil(TemplateContextBuilder.publishedSlug(vanity: nil, hash: "ab12cd", isPublished: nil))
  }

  func test_publishedSlug_publishedPrefersVanityThenHash() {
    XCTAssertEqual(
      TemplateContextBuilder.publishedSlug(vanity: "jordan-lee", hash: "ab12cd", isPublished: true), "jordan-lee")
    XCTAssertEqual(
      TemplateContextBuilder.publishedSlug(vanity: nil, hash: "ab12cd", isPublished: true), "ab12cd")
  }

  func test_unpublishedProfileLeavesProfileLinkUnresolved() {
    let slug = TemplateContextBuilder.publishedSlug(vanity: "jordan-lee", hash: "ab12cd", isPublished: false)
    let d = TemplateContextBuilder.buildDerived(
      prefs: [:], positions: [], metrics: [], events: [], profileSlug: slug,
      transcriptURL: nil, videoPrimaryURL: nil, gradYear: nil, now: now)
    XCTAssertNil(d["profileLink"])
  }

  func test_publishedHashOnlyProfileLinksToHashSlug() {
    let slug = TemplateContextBuilder.publishedSlug(vanity: nil, hash: "ab12cd", isPublished: true)
    let d = TemplateContextBuilder.buildDerived(
      prefs: [:], positions: [], metrics: [], events: [], profileSlug: slug,
      transcriptURL: nil, videoPrimaryURL: nil, gradYear: nil, now: now)
    XCTAssertEqual(d["profileLink"], "https://myrecruitingcompass.com/p/ab12cd")
  }

  func test_gradeAppropriateHsCoach() {
    let d = TemplateContextBuilder.buildDerived(
      prefs: ["twelfth_grade_coach": "Coach Twelve", "ninth_grade_coach": "Coach Nine"],
      positions: [], metrics: [], events: [], profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: 2027, now: now)
    XCTAssertEqual(d["hsCoachName"], "Coach Twelve")
  }

  func test_hsCoachFallbackWhenGradeMissing() {
    let d = TemplateContextBuilder.buildDerived(
      prefs: ["tenth_grade_coach": "Coach Ten"],
      positions: [], metrics: [], events: [], profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: nil, now: now)
    XCTAssertEqual(d["hsCoachName"], "Coach Ten", "falls back 12→9 when grade unknown")
  }

  func test_eventScheduleAndNextEvent() {
    let events = [EventLite(name: "Showcase", startDate: "2026-09-05", endDate: "2026-09-06",
                            location: nil, city: "Columbus", state: "OH", url: nil)]
    let d = TemplateContextBuilder.buildDerived(
      prefs: [:], positions: [], metrics: [], events: events, profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: nil, now: now)
    XCTAssertEqual(d["eventSchedule"], "- Sep 5 — Showcase, Columbus, OH")
    XCTAssertEqual(d["nextEventName"], "Showcase")
    XCTAssertEqual(d["nextEventDates"], "Sep 5–Sep 6")
  }

  func test_emptyInputsProduceNoKeys() {
    let d = TemplateContextBuilder.buildDerived(
      prefs: [:], positions: [], metrics: [], events: [], profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: nil, now: now)
    XCTAssertNil(d["sport"])
    XCTAssertNil(d["hsCoachName"])
    XCTAssertNil(d["eventSchedule"])
  }
}
