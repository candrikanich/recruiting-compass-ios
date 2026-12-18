import XCTest
@testable import TheRecruitingCompass

final class DashboardSummaryTests: XCTestCase {
  nonisolated deinit {}

  private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
  }()
  private let now = ISO8601DateFormatter().date(from: "2026-12-18T15:30:00Z")!

  // MARK: - Decoding

  func testDecodesTheContractAndIgnoresKeysItDoesNotKnow() throws {
    let summary = try JSONDecoder().decode(DashboardSummary.self, from: Data(DashboardSummaryFixtures.fullJSON.utf8))

    XCTAssertEqual(summary.contract, 1)
    XCTAssertEqual(summary.athleteId, "athlete-1")
    XCTAssertEqual(summary.counts?.eventsUpcoming, 3)
    XCTAssertEqual(summary.counts?.schoolsWithOffers, 2)
    XCTAssertEqual(summary.upcomingEvents?.first?.registered, true)
    XCTAssertEqual(summary.schools?.first?.studentSize, 20000)
    XCTAssertEqual(summary.interactions30d?.last?.occurredAt, nil)
    XCTAssertEqual(summary.coachFollowup?.total, 6)
    XCTAssertEqual(summary.metricsRecent?.first?.value, 82.5)
  }

  func testDecodesAParentWithNoPlayer() throws {
    let summary = try JSONDecoder().decode(DashboardSummary.self, from: Data(DashboardSummaryFixtures.noPlayerJSON.utf8))

    XCTAssertNil(summary.athleteId)
    XCTAssertEqual(summary.counts?.schools, 0)
    XCTAssertEqual(summary.upcomingEvents, [])
  }

  func testDecodesWhenTheServerOmitsEverythingButTheRowIds() throws {
    let json = #"{"upcoming_events": [{"id": "e1"}], "coach_followup": {"items": [{"id": "c1"}]}}"#

    let summary = try JSONDecoder().decode(DashboardSummary.self, from: Data(json.utf8))
    let body = summary.body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertEqual(body.events.map(\.id), ["e1"])
    XCTAssertEqual(body.coachesNeedingFollowup.map(\.id), ["c1"])
    XCTAssertEqual(body.stats.schoolCount, 0)
    XCTAssertEqual(body.followupTotal, 1)
  }

  // MARK: - Mapping

  func testMapsCountsToStats() {
    let body = DashboardSummaryFixtures.full.body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertEqual(body.stats.schoolCount, 2)
    XCTAssertEqual(body.stats.coachCount, 7)
    XCTAssertEqual(body.stats.interactionCount, 40)
    XCTAssertEqual(body.stats.interactionsThisMonth, 6)
    XCTAssertEqual(body.stats.upcomingEventCount, 3)
    XCTAssertEqual(body.stats.totalOffers, 4)
    XCTAssertEqual(body.stats.acceptedOffers, 1)
    XCTAssertEqual(body.stats.acceptanceRate, 0.25)
    XCTAssertEqual(body.stats.schoolsWithOffers, 2)
  }

  func testNoOffersMeansNoAcceptanceRate() {
    let body = DashboardSummaryFixtures.decode(DashboardSummaryFixtures.noPlayerJSON)
      .body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertNil(body.stats.acceptanceRate)
    XCTAssertTrue(body.events.isEmpty)
    XCTAssertTrue(body.interactionTrends.isEmpty)
    XCTAssertNil(body.interactionTrendsLastDate)
  }

  func testMapsEventsSchoolsCoachesAndMetrics() throws {
    let body = DashboardSummaryFixtures.full.body(familyUnitId: "family-1", now: now, calendar: utc)

    let event = try XCTUnwrap(body.events.first)
    XCTAssertEqual([event.id, event.name, event.type, event.startDate], ["e1", "Showcase", "showcase", "2026-12-20"])
    XCTAssertEqual(event.schoolId, "s1")
    XCTAssertTrue(event.registered)

    XCTAssertEqual(body.schools.map(\.name), ["Alpha U", "Beta College"])
    XCTAssertEqual(body.schools.first?.academicInfo?.studentSize, 20000)
    XCTAssertNil(body.schools.last?.academicInfo)
    XCTAssertEqual(body.schools.first?.familyUnitId, "family-1")

    let coach = try XCTUnwrap(body.coachesNeedingFollowup.first)
    XCTAssertEqual(coach.fullName, "Pat Lee")
    XCTAssertEqual(coach.schoolId, "s1")
    XCTAssertNil(coach.lastContactDate)
    XCTAssertEqual(body.followupTotal, 6)
    XCTAssertEqual(body.coachTotal, 7)

    let metric = try XCTUnwrap(body.metrics.first)
    XCTAssertEqual(metric.value, 82.5)
    XCTAssertEqual(metric.unit, "mph")
    XCTAssertEqual(metric.metricType.rawValue, "velocity")
  }

  func testInteractionTrendsBucketByDayWithOccurredAtBeforeCreatedAt() {
    let body = DashboardSummaryFixtures.full.body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertEqual(body.interactionTrends.map(\.id), ["2026-12-10", "2026-12-17"])
    XCTAssertEqual(body.interactionTrends.map(\.count), [1, 1])
    XCTAssertEqual(body.interactionTrendsLastDate, ISO8601DateFormatter().date(from: "2026-12-17T20:00:00Z"))
  }

  func testAnEmptyWindowFallsBackToTheServersLastContact() {
    let json = DashboardSummaryFixtures.noPlayerJSON
      .replacingOccurrences(of: #""last_contact_at": null"#, with: #""last_contact_at": "2026-01-05T09:00:00.5+00:00""#)

    let body = DashboardSummaryFixtures.decode(json).body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertTrue(body.interactionTrends.isEmpty)
    XCTAssertEqual(body.interactionTrendsLastDate?.timeIntervalSince1970 ?? 0, 1_767_603_600.5, accuracy: 0.001)
  }

  func testAMetricWithoutADateIsDroppedNotShownAs1970() {
    let json = #"{"metrics_recent": [{"id": "m1", "metric_type": "velocity", "value": 80, "recorded_date": null}]}"#

    let body = DashboardSummaryFixtures.decode(json).body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertTrue(body.metrics.isEmpty)
  }
}
