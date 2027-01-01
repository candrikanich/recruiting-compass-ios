import XCTest
import SwiftUI
@testable import TheRecruitingCompass

@MainActor
final class CoachDetailComponentsTests: XCTestCase {
  nonisolated deinit {}

  private var testCoach: Coach!
  private var testSchool: School!

  override func setUp() async throws {
    testCoach = makeCoach(id: "coach-1", firstName: "John", lastName: "Smith")
    testSchool = makeSchool(id: "school-1", name: "State University")
  }

  override func tearDown() async throws {
    testCoach = nil
    testSchool = nil
  }

  // MARK: - Test Helpers

  private func makeCoach(
    id: String,
    firstName: String = "John",
    lastName: String = "Smith",
    email: String? = "john@school.edu",
    phone: String? = "555-1234",
    position: String = "head",
    notes: String? = nil
  ) -> Coach {
    Coach(
      id: id,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      position: position,
      schoolId: "school-1",
      twitterHandle: "@coach",
      instagramHandle: "@coach",
      notes: notes,
      lastContactDate: "2026-02-01T10:00:00Z",
      createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z"
    )
  }

  private func makeSchool(id: String, name: String) -> School {
    School(
      id: id, userId: "user-1", name: name, location: "City, ST", city: "City", state: "ST",
      division: "D1", conference: "Big Ten", ranking: nil, isFavorite: false, website: nil,
      faviconUrl: nil, twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil,
      pros: [], cons: [], offerDetails: nil,
      academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
      recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "family-1", createdBy: nil, updatedBy: nil,
      createdAt: "2025-01-01T00:00:00Z", updatedAt: "2025-01-01T00:00:00Z"
    )
  }


  // MARK: - CoachDetailHeader Tests

  func testCoachDetailHeader_rendersWithAllFields() {
    let header = CoachDetailHeader(coach: testCoach, school: testSchool)

    let hostingController = UIHostingController(rootView: header)

    XCTAssertNotNil(hostingController.view)
    // Component should render initials, name, role badge, and school name
  }

  func testCoachDetailHeader_rendersWithoutSchool() {
    let header = CoachDetailHeader(coach: testCoach, school: nil)

    let hostingController = UIHostingController(rootView: header)

    XCTAssertNotNil(hostingController.view)
    // Component should render without crashing when school is nil
  }

  func testCoachDetailHeader_rendersInitials() {
    let coach = makeCoach(id: "coach-1", firstName: "Jane", lastName: "Doe")
    let header = CoachDetailHeader(coach: coach, school: testSchool)

    XCTAssertEqual(coach.initials, "JD")

    let hostingController = UIHostingController(rootView: header)
    XCTAssertNotNil(hostingController.view)
  }

  // MARK: - ContactInfoSection Tests

  func testContactInfoSection_rendersAllContactFields() {
    let section = ContactInfoSection(coach: testCoach)

    let hostingController = UIHostingController(rootView: section)

    XCTAssertNotNil(hostingController.view)
    // Should render email, phone, Twitter, and Instagram
  }

  func testContactInfoSection_handlesOptionalFields() {
    let coachMinimal = makeCoach(
      id: "coach-2",
      email: nil,
      phone: nil
    )
    let section = ContactInfoSection(coach: coachMinimal)

    let hostingController = UIHostingController(rootView: section)

    XCTAssertNotNil(hostingController.view)
    // Should render without crashing when optional fields are nil
  }

  func testContactInfoSection_rendersOnlyAvailableFields() {
    let coachPartial = Coach(
      id: "coach-3",
      firstName: "Test",
      lastName: "Coach",
      email: "test@example.com",
      phone: nil, // No phone
      position: "head",
      schoolId: "school-1",
      twitterHandle: nil, // No Twitter
      instagramHandle: nil, // No Instagram
      notes: nil,
      lastContactDate: nil,
      createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z"
    )

    let section = ContactInfoSection(coach: coachPartial)

    let hostingController = UIHostingController(rootView: section)

    XCTAssertNotNil(hostingController.view)
    // Should only render email section
  }

  // MARK: - CoachAlertsSection Tests

  func testAlertsSection_leavesNoGapWhenNothingIsOverdue() {
    let insights = CoachInsights(
      daysSinceContact: 3, isOverdue: false, totalInteractions: 12,
      sent: 6, received: 6, responseRate: 50, mostUsedChannel: .email)
    let stack = VStack(spacing: 16) {
      Color.clear.frame(height: 10)
      CoachAlertsSection(insights: insights)
      Color.clear.frame(height: 10)
    }

    let size = UIHostingController(rootView: stack).sizeThatFits(in: CGSize(width: 375, height: 1000))

    XCTAssertEqual(size.height, 36, accuracy: 0.5)
  }

  // MARK: - CoachStatsGrid Tests

  func testStatsGrid_rendersWithAllStats() {
    let insights = CoachInsights(
      daysSinceContact: 3, isOverdue: false, totalInteractions: 12,
      sent: 6, received: 6, responseRate: 50, mostUsedChannel: .email)

    let grid = CoachStatsGrid(insights: insights)

    let hostingController = UIHostingController(rootView: grid)

    XCTAssertNotNil(hostingController.view)
  }

  func testStatsGrid_handlesNilValues() {
    let insights = CoachInsights(
      daysSinceContact: nil, isOverdue: false, totalInteractions: 0,
      sent: 0, received: 0, responseRate: 0, mostUsedChannel: nil)

    let grid = CoachStatsGrid(insights: insights)

    let hostingController = UIHostingController(rootView: grid)

    XCTAssertNotNil(hostingController.view)
    // Should display "—" for nil values
  }

  func testStatsGrid_saysMostUsedSoFar_neverPreferred() async throws {
    let cards = try await statsCards(textSize: .large)

    XCTAssertTrue(cards.contains { $0.label.localizedCaseInsensitiveContains("most used so far") }, "\(cards)")
    XCTAssertFalse(cards.contains { $0.label.localizedCaseInsensitiveContains("prefer") }, "\(cards)")
  }

  /// Three across is too narrow for the label once text grows.
  func testStatsGrid_stacksTheCardsAtLargeTextSizes() async throws {
    for textSize in [ContentSizeCategory.extraLarge, .accessibilityExtraExtraExtraLarge] {
      let frames = try await statsCards(textSize: textSize).map(\.frame)

      XCTAssertEqual(frames.count, 3, "\(textSize)")
      XCTAssertEqual(Set(frames.map { $0.minX.rounded() }).count, 1, "\(textSize): \(frames)")
      XCTAssertEqual(Set(frames.map { $0.minY.rounded() }).count, 3, "\(textSize): \(frames)")
    }
    let sideBySide = try await statsCards(textSize: .large).map(\.frame)
    XCTAssertEqual(Set(sideBySide.map { $0.minY.rounded() }).count, 1, "\(sideBySide)")
  }

  /// At the default size on a narrow phone the long label has to wrap; held to one line it would be cut off.
  func testStatsGrid_wrapsTheLongLabelOnANarrowScreen() {
    let grid = CoachStatsGrid(insights: statsInsights).environment(\.sizeCategory, .large)
    let host = UIHostingController(rootView: grid)

    let narrow = host.sizeThatFits(in: CGSize(width: 320, height: 1000)).height
    let wide = host.sizeThatFits(in: CGSize(width: 1000, height: 1000)).height

    XCTAssertGreaterThan(narrow, wide + 8)
  }

  private var statsInsights: CoachInsights {
    CoachInsights(
      daysSinceContact: 3, isOverdue: false, totalInteractions: 12,
      sent: 6, received: 6, responseRate: 50, mostUsedChannel: .phoneCall)
  }

  /// What VoiceOver reads for each card, and where the card is.
  private func statsCards(textSize: ContentSizeCategory) async throws -> [(label: String, frame: CGRect)] {
    AccessibilityAutomation.require()
    let grid = CoachStatsGrid(insights: statsInsights).environment(\.sizeCategory, textSize)
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    let host = UIHostingController(rootView: grid)
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    try await Task.sleep(for: .seconds(0.5))
    host.view.layoutIfNeeded()
    var seen = Set<ObjectIdentifier>()
    var cards: [(label: String, frame: CGRect)] = []
    collectCards(host.view, seen: &seen, into: &cards)
    return cards
  }

  private func collectCards(_ node: NSObject, seen: inout Set<ObjectIdentifier>, into cards: inout [(label: String, frame: CGRect)]) {
    guard seen.insert(ObjectIdentifier(node)).inserted else { return }
    if node.isAccessibilityElement, let label = node.accessibilityLabel, !label.isEmpty {
      cards.append((label, node.accessibilityFrame))
    }
    let count = node.accessibilityElementCount()
    var children: [NSObject] = []
    if count != NSNotFound, count > 0 {
      children = (0..<count).compactMap { node.accessibilityElement(at: $0) as? NSObject }
    }
    children += (node.accessibilityElements as? [NSObject]) ?? []
    children += (node as? UIView)?.subviews ?? []
    for child in children { collectCards(child, seen: &seen, into: &cards) }
  }

  func testStatsGrid_displaysCorrectContactStatus() {
    let stats = CoachStats(
      totalInteractions: 5,
      daysSinceContact: 1,
      preferredMethod: "Phone"
    )

    XCTAssertEqual(stats.contactStatusText, "1 days ago")
  }

  // MARK: - NotesSection Tests

  // MARK: - LoadingStateView Tests

  func testLoadingStateView_rendersWithMessage() {
    let loadingView = LoadingStateView(message: "Loading coach details")

    let hostingController = UIHostingController(rootView: loadingView)

    XCTAssertNotNil(hostingController.view)
  }

  func testLoadingStateView_rendersWithDifferentMessages() {
    let messages = [
      "Loading...",
      "Please wait",
      "Fetching data",
      "Loading coach details"
    ]

    for message in messages {
      let loadingView = LoadingStateView(message: message)
      let hostingController = UIHostingController(rootView: loadingView)

      XCTAssertNotNil(hostingController.view, "Should render with message: \(message)")
    }
  }

  // MARK: - InlineErrorView Tests

  func testInlineErrorView_rendersWithMessage() {
    let errorView = InlineErrorView(message: "Failed to load coach")

    let hostingController = UIHostingController(rootView: errorView)

    XCTAssertNotNil(hostingController.view)
  }

  func testInlineErrorView_rendersWithDifferentErrors() {
    let errorMessages = [
      "Coach not found",
      "Failed to load coach details",
      "Network error",
      "Unknown error"
    ]

    for message in errorMessages {
      let errorView = InlineErrorView(message: message)
      let hostingController = UIHostingController(rootView: errorView)

      XCTAssertNotNil(hostingController.view, "Should render with error: \(message)")
    }
  }

  // MARK: - CoachEditForm Tests

  func testCoachEditForm_rendersWithoutCrashing() {
    let editableCoach = EditableCoach(
      firstName: "John",
      lastName: "Smith",
      email: "john@school.edu",
      phone: "555-1234",
      position: "head",
      twitterHandle: "@coach",
      instagramHandle: "@coach",
      notes: "Test notes"
    )

    let form = CoachEditForm(
      editedCoach: .constant(editableCoach),
      validationErrors: [:],
      isSaving: false,
      onSave: {},
      onCancel: {}
    )

    let hostingController = UIHostingController(rootView: form)

    XCTAssertNotNil(hostingController.view)
  }

  func testCoachEditForm_rendersValidationErrors() {
    let editableCoach = EditableCoach(
      firstName: "",
      lastName: "",
      email: "invalid-email",
      phone: "",
      position: "head",
      twitterHandle: "",
      instagramHandle: "",
      notes: ""
    )

    let validationErrors = [
      "firstName": "First name is required",
      "lastName": "Last name is required",
      "email": "Enter a valid email address"
    ]

    let form = CoachEditForm(
      editedCoach: .constant(editableCoach),
      validationErrors: validationErrors,
      isSaving: false,
      onSave: {},
      onCancel: {}
    )

    let hostingController = UIHostingController(rootView: form)

    XCTAssertNotNil(hostingController.view)
    // Validation errors should be displayed
  }

  func testCoachEditForm_rendersSavingState() {
    let editableCoach = EditableCoach(
      firstName: "John",
      lastName: "Smith",
      email: "john@school.edu",
      phone: "555-1234",
      position: "head",
      twitterHandle: "@coach",
      instagramHandle: "@coach",
      notes: "Test notes"
    )

    let form = CoachEditForm(
      editedCoach: .constant(editableCoach),
      validationErrors: [:],
      isSaving: true,
      onSave: {},
      onCancel: {}
    )

    let hostingController = UIHostingController(rootView: form)

    XCTAssertNotNil(hostingController.view)
    // Save button should show loading indicator
  }
}
