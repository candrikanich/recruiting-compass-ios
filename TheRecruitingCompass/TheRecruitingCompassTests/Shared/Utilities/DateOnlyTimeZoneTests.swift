import XCTest
@testable import TheRecruitingCompass

/// ios#999: `date` columns hold a calendar day, not an instant. Each test switches the process
/// time zone, because reading them as UTC only goes wrong away from UTC and CI may run in it.
@MainActor
final class DateOnlyTimeZoneTests: XCTestCase {
  nonisolated deinit {}

  private static let zones = ["America/New_York", "America/Los_Angeles", "UTC", "Pacific/Kiritimati"]

  private var originalTZ: String?

  override func setUp() async throws {
    originalTZ = ProcessInfo.processInfo.environment["TZ"]
  }

  override func tearDown() async throws {
    if let originalTZ { setenv("TZ", originalTZ, 1) } else { unsetenv("TZ") }
    NSTimeZone.resetSystemTimeZone()
  }

  private func useTimeZone(_ identifier: String) {
    setenv("TZ", identifier, 1)
    NSTimeZone.resetSystemTimeZone()
    XCTAssertEqual(TimeZone.current.secondsFromGMT(), TimeZone(identifier: identifier)?.secondsFromGMT())
  }

  private func localDate(_ year: Int, _ month: Int, _ day: Int, hour: Int) throws -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
  }

  private func dayParts(_ date: Date) -> DateComponents {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar.dateComponents([.year, .month, .day], from: date)
  }

  private func decodeMetric(recordedDate: String) throws -> PerformanceMetric {
    let json = """
    {"id": "m1", "user_id": "u1", "metric_type": "velocity", "value": 90, "unit": "mph",
     "recorded_date": "\(recordedDate)", "verified": false, "created_at": "2027-01-15T12:00:00Z"}
    """
    return try JSONDecoder().decode(PerformanceMetric.self, from: Data(json.utf8))
  }

  private func makeViewModel(service: MockPerformanceService) -> PerformanceDashboardViewModel {
    let authManager = MockAuthManager()
    authManager.user = User(
      id: "user-1", email: "athlete@example.com", emailConfirmedAt: nil,
      createdAt: "2025-01-01T00:00:00Z", updatedAt: "2025-01-01T00:00:00Z", role: .player
    )
    let familyManager = FamilyManager(familyService: MockFamilyService(), authManager: authManager)
    familyManager.currentMember = FamilyMember(
      id: "member-1", userId: "user-1", familyUnitId: "family-1", role: "athlete",
      addedAt: "2025-01-01T00:00:00Z", user: nil
    )
    return PerformanceDashboardViewModel(
      performanceService: service, familyManager: familyManager, authManager: authManager, cache: InMemoryCache()
    )
  }

  // MARK: - Offers

  func testOfferDates_FallOnTheStoredDay() throws {
    for zone in Self.zones {
      useTimeZone(zone)
      let offer = makeTestOffer(offerDate: "2026-12-28", deadlineDate: "2027-01-15")

      XCTAssertEqual(dayParts(offer.displayOfferDate), DateComponents(year: 2026, month: 12, day: 28), zone)
      let deadline = try XCTUnwrap(offer.displayDeadlineDate)
      XCTAssertEqual(dayParts(deadline), DateComponents(year: 2027, month: 1, day: 15), zone)
    }
  }

  func testOfferEdit_KeepsDatesTheUserDidNotTouch() {
    for zone in Self.zones {
      useTimeZone(zone)
      let offer = makeTestOffer(offerDate: "2026-12-28", deadlineDate: "2027-01-15")

      let request = OfferUpdateRequest(from: OfferEditData(from: offer))

      XCTAssertEqual(request.offerDate, "2026-12-28", zone)
      XCTAssertEqual(request.deadlineDate, "2027-01-15", zone)
    }
  }

  /// UTC+14 and UTC-11 are 25 hours apart, so in at least one of them the local day differs from
  /// the UTC day whenever this runs.
  func testDaysUntilDeadline_CountsFromTheLocalDay() {
    for zone in ["Pacific/Kiritimati", "Pacific/Pago_Pago"] {
      useTimeZone(zone)
      let today = dayParts(.now)
      let stored = String(format: "%04d-%02d-%02d", today.year!, today.month!, today.day!)

      XCTAssertEqual(makeTestOffer(deadlineDate: stored).daysUntilDeadline, 0, zone)
    }
  }

  // MARK: - Performance results

  func testRecordedDate_FallsOnTheStoredDay() throws {
    for zone in Self.zones {
      useTimeZone(zone)
      let metric = try decodeMetric(recordedDate: "2027-01-15")
      XCTAssertEqual(dayParts(metric.recordedDate), DateComponents(year: 2027, month: 1, day: 15), zone)
    }
  }

  func testAddMetric_SavesThePickedDay() async throws {
    for zone in Self.zones {
      useTimeZone(zone)
      for hour in [0, 12, 23] {
        let service = MockPerformanceService()
        let viewModel = makeViewModel(service: service)
        viewModel.addFormState.metricType = .velocity
        viewModel.addFormState.value = "90"
        viewModel.addFormState.recordedDate = try localDate(2027, 1, 15, hour: hour)

        await viewModel.addMetric()

        XCTAssertEqual(service.lastCreateRequest?.recordedDate, "2027-01-15", "\(zone) at \(hour):00")
      }
    }
  }

  func testUpdateMetric_KeepsADateTheUserDidNotTouch() async throws {
    for zone in Self.zones {
      useTimeZone(zone)
      let service = MockPerformanceService()
      let viewModel = makeViewModel(service: service)
      viewModel.startEditing(try decodeMetric(recordedDate: "2027-01-15"))

      await viewModel.updateMetric()

      XCTAssertEqual(service.lastUpdateRequest?.recordedDate, "2027-01-15", zone)
    }
  }
}
