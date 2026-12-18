// swiftlint:disable line_length
import Helpers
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

  // MARK: - Nulls and malformed rows

  func testStudentSizeAsAStringStillDecodes() {
    let json = #"{"schools": [{"id": "s1", "name": "A", "student_size": "12,000"}, {"id": "s2", "student_size": " 8000 "}, {"id": "s3", "student_size": 9500.0}]}"#

    let schools = DashboardSummaryFixtures.decode(json).schools

    XCTAssertEqual(schools?.map(\.studentSize), [nil, 8000, 9500])
    XCTAssertEqual(schools?.count, 3)
  }

  func testAMalformedRowIsDroppedAndTheRestSurvive() {
    let json = """
    {"upcoming_events": [{"id": "e1", "name": "ok"}, {"id": 7}, {"name": "no id"}, {"id": "e2", "registered": "yes"}, {"id": "e3"}],
     "coach_followup": {"total": 3, "items": [{"id": "c1"}, {"id": null}, {"id": "c2", "first_name": 5}]},
     "interactions_30d": [{"id": "i1", "type": "email"}, "junk"]}
    """

    let summary = DashboardSummaryFixtures.decode(json)

    XCTAssertEqual(summary.upcomingEvents?.map(\.id), ["e1", "e3"])
    XCTAssertEqual(summary.coachFollowup?.items?.map(\.id), ["c1"])
    XCTAssertEqual(summary.interactions30d?.map(\.id), ["i1"])
    XCTAssertEqual(summary.coachFollowup?.total, 3)
  }

  func testNullsInEveryNullableFieldStillDecode() throws {
    let json = """
    {"contract": null, "generated_at": null, "family_unit_id": null, "athlete_id": null, "timezone": null,
     "counts": {"schools": null, "coaches": null, "interactions": null, "interactions_this_month": null,
                "events_total": null, "events_upcoming": null, "offers_total": null, "offers_accepted": null,
                "schools_with_offers": null, "video_links": null},
     "last_contact_at": null,
     "upcoming_events": [{"id": "e1", "name": null, "type": null, "start_date": null, "end_date": null,
                          "location": null, "school_id": null, "registered": null}],
     "schools": [{"id": "s1", "name": null, "city": null, "state": null, "division": null, "conference": null,
                  "status": null, "status_changed_at": null, "is_favorite": null, "fit_tier": null,
                  "favicon_url": null, "student_size": null, "latitude": null, "longitude": null}],
     "interactions_30d": [{"id": "i1", "school_id": null, "type": null, "direction": null,
                           "occurred_at": null, "created_at": null}],
     "coach_followup": {"threshold_days": null, "total": null,
       "items": [{"id": "c1", "first_name": null, "last_name": null, "role": null, "school_id": null,
                  "email": null, "phone": null, "last_contact_date": null}]},
     "metrics_recent": [{"id": "m1", "metric_type": null, "value": null, "unit": null, "recorded_date": null,
                         "verified": null}]}
    """

    let summary = try JSONDecoder().decode(DashboardSummary.self, from: Data(json.utf8))
    let body = summary.body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertEqual(body.events.count, 1)
    XCTAssertEqual(body.schools.count, 1)
    XCTAssertNil(body.schools.first?.academicInfo)
    XCTAssertEqual(body.coachesNeedingFollowup.count, 1)
    XCTAssertTrue(body.metrics.isEmpty)
    XCTAssertEqual(body.stats.schoolCount, 0)
  }

  func testAMetricWithANullValueIsDroppedNotShownAsZero() {
    let json = #"{"metrics_recent": [{"id": "m1", "metric_type": "velocity", "value": null, "unit": "mph", "recorded_date": "2026-12-15"}, {"id": "m2", "metric_type": "velocity", "value": 80, "unit": null, "recorded_date": "2026-12-14"}]}"#

    let body = DashboardSummaryFixtures.decode(json).body(familyUnitId: "family-1", now: now, calendar: utc)

    XCTAssertEqual(body.metrics.map(\.id), ["m2"])
    XCTAssertEqual(body.metrics.first?.unit, "")
  }

  func testAWrongTypedCountFailsTheDecodeSoTheLoadFallsBack() {
    let json = #"{"counts": {"schools": "many"}}"#

    XCTAssertThrowsError(try JSONDecoder().decode(DashboardSummary.self, from: Data(json.utf8)))
  }

  // MARK: - Coordinates

  func testSchoolCoordinatesAreCarriedWhenPresentAndAbsentWhenNot() {
    let json = #"{"schools": [{"id": "s1", "latitude": 30.28, "longitude": -97.73}, {"id": "s2"}, {"id": "s3", "latitude": "40.5", "longitude": null}]}"#

    let schools = DashboardSummaryFixtures.decode(json).body(familyUnitId: "family-1", now: now, calendar: utc).schools

    XCTAssertEqual(schools[0].academicInfo?.latitude, 30.28)
    XCTAssertEqual(schools[0].academicInfo?.longitude, -97.73)
    XCTAssertNil(schools[1].academicInfo)
    XCTAssertEqual(schools[2].academicInfo?.latitude, 40.5)
    XCTAssertNil(schools[2].academicInfo?.longitude)
  }

  // MARK: - Request and report

  func testTheRequestAsksForTenUpcomingEvents() {
    let params = DashboardSummaryServiceImpl.params(familyUnitId: "family-1", timeZone: "America/Chicago")

    XCTAssertEqual(params["p_upcoming_limit"], .integer(10))
    XCTAssertEqual(params["p_family_unit_id"], .string("family-1"))
    XCTAssertEqual(params["p_tz"], .string("America/Chicago"))
  }

  func testTheFailureReportNamesTheCodingPathButNoValues() throws {
    let json = #"{"counts": {"schools": "secret-value"}}"#
    let error = try XCTUnwrap(
      { () -> Error? in
        do { _ = try JSONDecoder().decode(DashboardSummary.self, from: Data(json.utf8)); return nil } catch { return error }
      }()
    )

    let message = CrashReporting.dashboardSummaryFailureMessage(error)

    XCTAssertEqual(message, "dashboard_summary_v1 failed: DecodingError at counts.schools")
    XCTAssertFalse(message.contains("secret-value"))
  }

  private enum Offline: Error { case secretHost(String) }

  func testANonDecodeFailureReportsOnlyItsType() {
    XCTAssertEqual(
      CrashReporting.dashboardSummaryFailureMessage(Offline.secretHost("db.internal.example")),
      "dashboard_summary_v1 failed: Offline"
    )
  }
}

@MainActor
final class DashboardSummaryCoachDetailTests: XCTestCase {
  nonisolated deinit {}

  private func summaryCoach() -> Coach {
    DashboardSummaryFixtures.full.body(familyUnitId: "family-1").coachesNeedingFollowup[0]
  }

  private func fullCoach() -> Coach {
    Coach(
      id: "c1", firstName: "Pat", lastName: "Lee", schoolId: "s1", notes: "Prefers texts", tags: ["priority"],
      followUpThresholdDays: 30, createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-02-01T00:00:00Z"
    )
  }

  func testSummaryCoachesAreNeverHandedToTheDetailScreen() {
    let seed = CoachFollowupWidget.detailSeed(coaches: [summaryCoach()], schools: [], isPartial: true)

    XCTAssertTrue(seed.coaches.isEmpty)
    XCTAssertTrue(seed.schools.isEmpty)
  }

  func testFullCoachesStillSeedTheDetailScreenOnThePerTablePath() {
    let seed = CoachFollowupWidget.detailSeed(coaches: [fullCoach()], schools: [], isPartial: false)

    XCTAssertEqual(seed.coaches.map(\.id), ["c1"])
  }

  func testDetailFromTheSummaryPathFetchesTheFullCoachAndCachesThat() async {
    let service = MockCoachesService()
    service.stubbedCoaches = [fullCoach()]
    let cache = InMemoryCache()
    let seed = CoachFollowupWidget.detailSeed(coaches: [summaryCoach()], schools: [], isPartial: true)
    let sut = CoachDetailViewModel(
      coachId: "c1", allCoaches: seed.coaches, allSchools: seed.schools, coachesService: service,
      authManager: MockAuthManager(), cache: cache
    )

    await sut.loadCoach()

    XCTAssertEqual(service.fetchCoachCallCount, 1)
    XCTAssertEqual(sut.coach?.tags, ["priority"])
    XCTAssertEqual(sut.coach?.notes, "Prefers texts")
    XCTAssertEqual(sut.coach?.followUpThresholdDays, 30)
    let cached = await cache.get(Coach.self, forKey: "coach:c1")
    XCTAssertEqual(cached?.tags, ["priority"])
  }

  func testOutreachFromTheSummaryPathUsesTheFullCoach() async {
    let full = Coach(
      id: "c1", firstName: "Pat", lastName: "Lee", schoolId: "s1", instagramHandle: "@patlee",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-02-01T00:00:00Z"
    )

    let used = await CoachFollowupWidget.coachForOutreach(summaryCoach(), isPartial: true) { _ in full }

    XCTAssertEqual(used.contactInstagram, "@patlee")
  }

  func testOutreachKeepsTheListedCoachWhenTheFullReadFailsOrIsNotNeeded() async {
    let listed = summaryCoach()
    var fetched = 0

    let failed = await CoachFollowupWidget.coachForOutreach(listed, isPartial: true) { _ in fetched += 1; return nil }
    let complete = await CoachFollowupWidget.coachForOutreach(listed, isPartial: false) { _ in fetched += 1; return nil }

    XCTAssertEqual(failed, listed)
    XCTAssertEqual(complete, listed)
    XCTAssertEqual(fetched, 1)
  }
}
