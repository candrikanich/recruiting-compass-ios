import XCTest
@testable import TheRecruitingCompass

final class StubMetricsService: ResumeManaging, @unchecked Sendable {
  var rows: [TemplateMetricRow]
  var error: Error?
  private(set) var fetchedAthleteIds: [String] = []

  init(rows: [TemplateMetricRow] = []) { self.rows = rows }

  func fetchAccount(athleteId: String) async throws -> ResumeAccount? { nil }

  func fetchMetrics(athleteId: String) async throws -> [TemplateMetricRow] {
    fetchedAthleteIds.append(athleteId)
    if let error { throw error }
    return rows
  }
}

/// ios#1052: the preview shows what web `buildPublicMetrics` would, from the same rows.
@MainActor
final class PublicProfileMetricsTests: XCTestCase {
  private func row(
    _ type: String = "velocity", value: Double? = 80, on recorded: String? = "2026-03-01",
    source: String? = "Coach", created: String? = nil, primary: Bool? = nil, verified: Bool? = nil,
    display: String? = nil
  ) -> TemplateMetricRow {
    TemplateMetricRow(
      metricType: type, value: value, displayValue: display, isPrimary: primary, verified: verified,
      recordedDate: recorded, source: source, createdAt: created)
  }

  private func entries(_ rows: [TemplateMetricRow]) -> [PublicProfileData.MetricEntry] {
    PublicProfileViewModel.buildMetrics(from: rows)
  }

  private func keys(_ rows: [TemplateMetricRow]) -> [String] { entries(rows).map(\.key) }

  func testRecordedDateBeatsTheDayItWasTypedIn() {
    let rows = [
      row(value: 78, on: "2026-03-01", created: "2026-12-30T12:00:00+00:00"),
      row(value: 84, on: "2026-10-04", created: "2026-10-04T12:00:00+00:00")
    ]
    XCTAssertEqual(entries(rows).map(\.value), ["84.0"])
    XCTAssertEqual(entries(rows.reversed()).map(\.value), ["84.0"])
    XCTAssertEqual(entries(rows).first?.sourceAndDate, "Coach, Oct 4, 2026")
  }

  func testSameDayReadingsAreSettledByWhenTheyWereTypedIn() {
    let rows = [
      row(value: 82, created: "2026-03-01T09:00:00+00:00"),
      row(value: 84, created: "2026-03-01T17:00:00+00:00")
    ]
    XCTAssertEqual(entries(rows).map(\.value), ["84.0"])
    XCTAssertEqual(entries(rows.reversed()).map(\.value), ["84.0"])
  }

  func testAnyReadingOfAKindMakesItPrimary() {
    let rows = [
      row("exit_velo", on: "2026-10-04"),
      row("era", on: "2026-03-01"),
      row("era", on: "2026-01-01", source: nil, primary: true)
    ]
    XCTAssertEqual(keys(rows), ["era", "exit_velo"])
  }

  func testPrimaryRanksAboveVerified() {
    let rows = [
      row("exit_velo", on: "2026-10-04", verified: true),
      row("era", on: "2026-01-01", primary: true)
    ]
    XCTAssertEqual(keys(rows), ["era", "exit_velo"])
  }

  func testVerifiedRankComesOnlyFromTheShownReading() {
    let rows = [
      row("velocity", on: "2026-01-01", verified: true),
      row("velocity", on: "2026-03-01"),
      row("exit_velo", on: "2026-02-01", verified: true),
      row("sixty_time", on: "2026-10-04")
    ]
    XCTAssertEqual(keys(rows), ["exit_velo", "sixty_time", "velocity"])
  }

  func testFiveKindsAreCutToTheFourThatRankFirst() {
    let rows = [
      row("velocity", on: "2026-02-01"),
      row("exit_velo", on: "2026-09-01"),
      row("batting_avg", on: "2026-01-01"),
      row("sixty_time", on: "2026-10-01"),
      row("pop_time", on: "2026-05-01")
    ]
    XCTAssertEqual(keys(rows), ["sixty_time", "exit_velo", "pop_time", "velocity"])
  }

  func testEqualDatesAcrossKindsAreOrderedByWhenTheyWereTypedIn() {
    // The later one sorts last by name, which is what a full tie falls back to.
    let rows = [
      row("exit_velo", created: "2026-03-01T09:00:00+00:00"),
      row("velocity", created: "2026-03-01T10:00:00+00:00")
    ]
    XCTAssertEqual(keys(rows), ["velocity", "exit_velo"])
  }

  func testReadingWithNoSourceOrNoDateIsLeftOff() {
    XCTAssertTrue(entries([row(source: nil)]).isEmpty)
    XCTAssertTrue(entries([row(source: "")]).isEmpty)
    XCTAssertTrue(entries([row(source: " \n\t ")]).isEmpty)
    XCTAssertTrue(entries([row(on: nil)]).isEmpty)
    XCTAssertTrue(entries([row(on: "soon")]).isEmpty)
  }

  func testAnOlderSourcedReadingIsShownOverANewerUnsourcedOne() {
    let rows = [row(value: 90, on: "2026-10-04", source: "  "), row(value: 84, on: "2026-03-01")]
    XCTAssertEqual(entries(rows).map(\.value), ["84.0"])
  }

  func testSourceWhitespaceIsCollapsed() {
    XCTAssertEqual(entries([row(source: "  Team \n  stats ")]).first?.sourceAndDate, "Team stats, Mar 1, 2026")
  }

  func testReadingWithNoValueIsIgnored() {
    let rows = [
      row("velocity", value: nil, on: "2026-10-04"),
      row("velocity", value: 84, on: "2026-03-01"),
      row("exit_velo", value: nil, source: nil),
      row("sixty_time", value: nil, source: "Coach", display: "   ")
    ]
    XCTAssertEqual(entries(rows).map(\.value), ["84.0"])
    XCTAssertEqual(SourcedReadings(rows).unsourced, [])
  }

  func testDisplayTextStandsInForAMissingNumber() {
    XCTAssertEqual(entries([row("velocity", value: nil, display: " 84-86 ")]).map(\.value), ["84-86"])
  }

  func testValueUnitAndLabelComeFromTheRegistry() {
    let entry = entries([row("batting_avg", value: 0.41, verified: true, display: "stale")]).first
    XCTAssertEqual(entry?.label, "Batting Average")
    XCTAssertEqual(entry?.value, ".410")
    XCTAssertEqual(entry?.unit, "")
    XCTAssertEqual(entry?.spokenSummary, "Batting Average, .410, Coach, Mar 1, 2026")
  }

  func testSpokenSummaryReadsTheUnitWithTheValue() {
    XCTAssertEqual(entries([row()]).first?.spokenSummary, "Fastball Velocity, 80.0 mph, Coach, Mar 1, 2026")
  }

  func testLeftOffKindsAreNamedOnceAndOnlyWhenNoReadingHasASource() {
    let rows = [
      row("era", on: "2026-03-01", source: nil),
      row("era", on: "2026-04-01", source: " "),
      row("velocity", on: "2026-10-04", source: nil),
      row("velocity", on: "2026-03-01")
    ]
    XCTAssertEqual(SourcedReadings(rows).unsourced, ["ERA"])
  }

  // MARK: - The preview

  private func makeVM(_ metrics: StubMetricsService, sections: [ProfileSection]? = nil) async -> PublicProfileViewModel {
    let auth = MockAuthManager()
    auth.setMockUser(User(
      id: "parent-1", email: "parent@example.com", emailConfirmedAt: nil,
      fullName: "Jamie Rivers", createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil
    ))
    let preferences = MockPreferenceService()
    preferences.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028, highSchool: "Mesa Ridge High School")
    let service = MockPublicProfileManaging()
    var profile = PlayerProfile(
      id: "p1", userId: "athlete-1", familyUnitId: "f1", hashSlug: "demo", isPublished: false,
      headerColor: "slate", createdAt: "", updatedAt: ""
    )
    if let sections { profile.sectionConfig = sections }
    service.stubProfile = profile
    let vm = PublicProfileViewModel(
      service: service, authManager: auth, targetUserId: "athlete-1", preferenceService: preferences,
      schoolsService: MockSchoolsService(), videoLinksService: MockVideoLinksService(),
      photoService: MockProfilePhotoService(), metricsService: metrics)
    await vm.load()
    await vm.assembleCard()
    return vm
  }

  func testPreviewReadsTheAthletesMetricsAndNamesWhatIsLeftOff() async {
    let metrics = StubMetricsService(rows: [row(), row("era", source: nil)])
    let vm = await makeVM(metrics)
    XCTAssertEqual(metrics.fetchedAthleteIds, ["athlete-1"])
    XCTAssertEqual(vm.cardData?.metrics?.map(\.key), ["velocity"])
    XCTAssertEqual(vm.leftOffMetrics, ["ERA"])
  }

  func testNothingIsNamedWhileTheMetricsSectionIsHidden() async {
    let vm = await makeVM(StubMetricsService(rows: [row("era", source: nil)]))
    XCTAssertEqual(vm.leftOffMetrics, ["ERA"])
    vm.toggleSectionVisibility(.metrics)
    await vm.assembleCard()
    XCTAssertNil(vm.cardData?.metrics)
    XCTAssertEqual(vm.leftOffMetrics, [])
  }

  func testFailedMetricsLoadKeepsTheRestOfThePreviewAndDropsWhatWasShown() async {
    let metrics = StubMetricsService(rows: [row(), row("era", source: nil)])
    let vm = await makeVM(metrics)
    metrics.error = URLError(.notConnectedToInternet)
    await vm.assembleCard()
    XCTAssertEqual(vm.cardData?.metrics, [])
    XCTAssertEqual(vm.leftOffMetrics, [])
    XCTAssertEqual(vm.cardData?.academics?.highSchool, "Mesa Ridge High School")
  }

  func testNothingIsNamedOnceThereIsNoAthleteToShow() async {
    let auth = MockAuthManager()
    auth.setMockUser(User(
      id: "athlete-1", email: "casey@example.com", emailConfirmedAt: nil,
      fullName: "Casey Rivers", createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil
    ))
    let vm = PublicProfileViewModel(
      service: MockPublicProfileManaging(), authManager: auth, preferenceService: MockPreferenceService(),
      videoLinksService: MockVideoLinksService(), photoService: MockProfilePhotoService(),
      metricsService: StubMetricsService(rows: [row("era", source: nil)]))
    await vm.assembleCard()
    XCTAssertEqual(vm.leftOffMetrics, ["ERA"])
    auth.user = nil
    await vm.assembleCard()
    XCTAssertNil(vm.cardData)
    XCTAssertEqual(vm.leftOffMetrics, [])
  }

  // MARK: - Stored shape and copy

  /// A column left out of the select decodes as nil and silently changes which reading shows.
  func testMetricsQuerySelectsEveryColumnTheRuleReads() {
    XCTAssertEqual(
      Set(ResumeServiceImpl.metricColumns.components(separatedBy: ", ")),
      ["metric_type", "value", "display_value", "source", "recorded_date", "created_at", "is_primary", "verified"])
  }

  func testStoredRowDecodesWithoutAValue() throws {
    let json = """
      [{"metric_type": "velocity", "value": null, "display_value": null, "source": "Coach",
        "recorded_date": "2026-10-04", "created_at": "2026-10-05T12:00:00+00:00", "is_primary": true,
        "verified": true}]
      """
    let decoded = try JSONDecoder().decode([TemplateMetricRow].self, from: Data(json.utf8))
    let stored = try XCTUnwrap(decoded.first)
    XCTAssertNil(stored.value)
    XCTAssertEqual(stored.source, "Coach")
    XCTAssertEqual(stored.recordedDate, "2026-10-04")
    XCTAssertEqual(stored.createdAt, "2026-10-05T12:00:00+00:00")
    XCTAssertEqual(stored.isPrimary, true)
    XCTAssertEqual(stored.verified, true)
  }

  func testSourceHintSaysTheSourceIsPublic() {
    XCTAssertEqual(
      MetricSourceField.hint,
      "Where the number came from. It goes next to the date on your public profile, your resume and in messages "
        + "to coaches.")
  }
}
