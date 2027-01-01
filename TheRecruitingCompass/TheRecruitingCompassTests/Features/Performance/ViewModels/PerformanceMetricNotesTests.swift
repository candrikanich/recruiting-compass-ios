import XCTest
@testable import TheRecruitingCompass

@MainActor
final class PerformanceMetricNotesTests: XCTestCase {
  nonisolated deinit {}
  private var viewModel: PerformanceDashboardViewModel!
  private var service: MockPerformanceService!

  override func setUp() async throws {
    service = MockPerformanceService()
    let authManager = MockAuthManager()
    authManager.user = User(
      id: "user-1", email: "athlete@example.com", emailConfirmedAt: nil, createdAt: "", updatedAt: "", role: nil
    )
    let familyManager = FamilyManager(familyService: MockFamilyService(), authManager: authManager)
    familyManager.currentMember = FamilyMember(
      id: "member-1", userId: "user-1", familyUnitId: "family-1", role: "athlete",
      addedAt: "2025-01-01T00:00:00Z", user: nil
    )
    viewModel = PerformanceDashboardViewModel(
      performanceService: service,
      familyManager: familyManager,
      authManager: authManager,
      cache: InMemoryCache()
    )
  }

  override func tearDown() {
    viewModel = nil
    service = nil
  }

  private func edit(savedNotes: String?, _ change: (inout MetricFormState) -> Void) async throws -> [String: Any] {
    let metric = service.createTestMetric(id: "metric-1", value: 90, notes: savedNotes)
    viewModel.metrics = [metric]
    viewModel.startEditing(metric)
    change(&viewModel.editFormState)
    await viewModel.updateMetric()
    return try sentBody()
  }

  private func sentBody() throws -> [String: Any] {
    let request = try XCTUnwrap(service.lastUpdateRequest)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
  }

  func testClearedNotesAreSentAsNull() async throws {
    let body = try await edit(savedNotes: "Indoor cage") { $0.notes = "" }

    XCTAssertTrue(body["notes"] is NSNull, "notes: \(String(describing: body["notes"]))")
  }

  func testNotesOfOnlySpacesAreSentAsNull() async throws {
    let body = try await edit(savedNotes: "Indoor cage") { $0.notes = "  \n " }

    XCTAssertTrue(body["notes"] is NSNull, "notes: \(String(describing: body["notes"]))")
  }

  func testChangedNotesAreSentAsTyped() async throws {
    let body = try await edit(savedNotes: "Indoor cage") { $0.notes = "Outdoor field" }

    XCTAssertEqual(body["notes"] as? String, "Outdoor field")
  }

  func testUntouchedNotesAreLeftOutOfTheRequest() async throws {
    let body = try await edit(savedNotes: "Indoor cage") { $0.value = "95" }

    XCTAssertFalse(body.keys.contains("notes"))
    XCTAssertEqual(body["value"] as? Double, 95)
  }

  /// The form may be older than the saved row, so blank notes nobody typed must not clear it.
  func testUntouchedEmptyNotesAreLeftOutOfTheRequest() async throws {
    let body = try await edit(savedNotes: nil) { $0.value = "95" }

    XCTAssertFalse(body.keys.contains("notes"))
  }

  func testRemovingTheHeadlineMetricLeavesNotesAlone() async throws {
    let metric = service.createTestMetric(id: "metric-1", notes: "Indoor cage").withIsPrimary(true)
    viewModel.metrics = [metric]

    await viewModel.togglePrimary(metric)

    XCTAssertEqual(Set(try sentBody().keys), ["is_primary"])
  }

  func testAFailedSaveKeepsTheFormAndDoesNotReportSuccess() async throws {
    service.shouldSucceed = false

    _ = try await edit(savedNotes: "Indoor cage") { $0.notes = "" }

    XCTAssertEqual(viewModel.errorMessage, "Failed to update metric. Please try again.")
    XCTAssertTrue(viewModel.showEditSheet)
    XCTAssertEqual(viewModel.editFormState.notes, "")
    XCTAssertNil(viewModel.successMessage)
  }

  func testNewMetricNotesOfOnlySpacesAreNotSaved() async {
    viewModel.addFormState.metricType = .velocity
    viewModel.addFormState.value = "90"
    viewModel.addFormState.notes = "   "

    await viewModel.addMetric()

    XCTAssertEqual(service.createMetricCallCount, 1)
    XCTAssertNil(service.lastCreateRequest?.notes)
  }
}
