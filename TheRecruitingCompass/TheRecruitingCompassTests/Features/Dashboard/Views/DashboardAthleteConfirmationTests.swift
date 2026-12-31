import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Renders the real `DashboardView` over mock services, so these fail if Home stops showing or refreshing the
/// parent's athlete confirmation prompt.
@MainActor
final class DashboardAthleteConfirmationTests: XCTestCase {
  nonisolated deinit {}

  private static let title = "Confirm your athlete's account"
  private static let genericVerifyTitle = "Please verify your email address"

  private let guardianService = MockGuardianService()
  private let confirmationAuth = MockAuthManager()
  private let emailAuth = MockAuthManager()
  private let dashboardAuth = MockAuthManager()
  private lazy var family = ParentViewingAthleteFixture.makeFamilyManager(authManager: dashboardAuth)
  private lazy var dashboard = DashboardViewModel(
    authManager: dashboardAuth, dashboardService: MockDashboardService(), taskStorage: MockQuickTaskStorage(),
    familyManager: family, preferenceService: MockPreferenceService(), recommendationService: NoRecommendations(),
    deadlinesService: MockDeadlinesService(), videoLinksService: MockVideoLinksService())
  private lazy var confirmations = AthleteConfirmationViewModel(
    guardianService: guardianService, authManager: confirmationAuth, announcer: MockAccessibilityAnnouncer())
  private var window: UIWindow?

  private struct NoRecommendations: SchoolRecommendationManaging {
    func fetchRecommendations(athleteId: String, limit: Int) async throws -> [SchoolRecommendation] { [] }
    func dismissRecommendation(catalogKey: String, athleteId: String) async throws {}
  }

  override func setUp() async throws {
    while AuthManager.shared.isCheckingSession { await Task.yield() }
    signInParent(confirmationAuth)
    signInParent(emailAuth)
    offerAnAthlete(emailVerified: true)
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window?.rootViewController = nil
    window = nil
  }

  // MARK: - Harness

  private func signInParent(_ auth: MockAuthManager, id: String = "parent-user-1") {
    let user = User(
      id: id, email: "parent@example.com", emailConfirmedAt: nil, fullName: "Pat Parent",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)
    auth.setMockSession(Session(
      accessToken: "t", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r", user: user))
    auth.user = user
  }

  private func offerAnAthlete(emailVerified: Bool) {
    guardianService.mockConfirmations = PendingConfirmations(
      athletes: [UnconfirmedAthlete(id: "a1", name: "Alex Athlete")], emailVerified: emailVerified)
  }

  private func showHome(_ sizeClass: UserInterfaceSizeClass = .compact) async throws {
    AccessibilityAutomation.require()
    let view = DashboardView(
      viewModel: dashboard,
      emailVerificationBannerViewModel: EmailVerificationBannerViewModel(authManager: emailAuth),
      nuxProgressManager: NuxProgressManager(
        service: MockNuxProgressService(), roleProvider: { .parent }, errorReporter: { _ in }),
      athleteConfirmationViewModel: confirmations)
      .environment(\.horizontalSizeClass, sizeClass)
      .environment(FamilyManager(familyService: MockFamilyService(), authManager: dashboardAuth))
      .environment(AuthManager.shared)
      .environment(EntitlementStore(service: MockEntitlementService()))
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: NavigationStack { view })
    window.makeKeyAndVisible()
    self.window = window
    try await waitUntil("Home loaded") { self.dashboard.stats != nil && !self.dashboard.isLoading }
    await settle()
  }

  private var labels: [String] {
    window.map { VoiceOverProbe.focusableLabels(in: $0) } ?? []
  }

  private func waitUntil(
    _ what: String, file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool
  ) async throws {
    for _ in 0..<200 where !condition() {
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertTrue(condition(), what, file: file, line: line)
  }

  private func settle() async {
    try? await Task.sleep(for: .milliseconds(500))
  }

  // MARK: - Placed in both layouts

  private func assertPromptShown(
    _ sizeClass: UserInterfaceSizeClass, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    // Loaded up front, so this is about placement alone.
    await confirmations.load()
    try await showHome(sizeClass)
    XCTAssertTrue(labels.contains(Self.title), "No prompt in \(labels)", file: file, line: line)
    XCTAssertTrue(labels.contains("Confirm Alex Athlete's account"), "No button in \(labels)", file: file, line: line)
  }

  func test_compactHome_showsThePrompt() async throws {
    try await assertPromptShown(.compact)
  }

  func test_regularHome_showsThePrompt() async throws {
    try await assertPromptShown(.regular)
  }

  // MARK: - Refreshing

  func test_homeAppearing_loadsThePrompt() async throws {
    try await showHome()

    XCTAssertEqual(guardianService.fetchConfirmationsCallCount, 1)
    XCTAssertTrue(labels.contains(Self.title), "No prompt in \(labels)")
  }

  func test_anotherParentSigningIn_reloadsThePrompt() async throws {
    try await showHome()
    let before = guardianService.fetchConfirmationsCallCount

    signInParent(confirmationAuth, id: "parent-user-2")

    try await waitUntil("the prompt reloads") { guardianService.fetchConfirmationsCallCount > before }
  }

  private func returnToForeground() {
    NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
  }

  func test_returningToTheApp_reloadsThePrompt() async throws {
    try await showHome()
    let before = guardianService.fetchConfirmationsCallCount

    returnToForeground()

    try await waitUntil("the prompt reloads") { guardianService.fetchConfirmationsCallCount > before }
  }

  func test_returningToTheApp_refreshesTheEmailBanner() async throws {
    try await showHome()
    let before = emailAuth.refreshSessionCallCount

    returnToForeground()

    try await waitUntil("the session is refreshed") { emailAuth.refreshSessionCallCount > before }
  }

  func test_pullToRefresh_reloadsThePrompt() async throws {
    try await showHome()
    let refresh = try XCTUnwrap(window.flatMap(Self.refreshControl(in:)), "Home has no pull-to-refresh")
    let before = guardianService.fetchConfirmationsCallCount

    refresh.sendActions(for: .valueChanged)

    try await waitUntil("the prompt reloads") { guardianService.fetchConfirmationsCallCount > before }
  }

  private static func refreshControl(in view: UIView) -> UIRefreshControl? {
    if let control = (view as? UIScrollView)?.refreshControl { return control }
    return view.subviews.lazy.compactMap(refreshControl(in:)).first
  }

  // MARK: - One resend control

  func test_verifiedParent_stillSeesTheGeneralEmailBanner() async throws {
    try await showHome()

    XCTAssertTrue(labels.contains(Self.genericVerifyTitle), "No general banner in \(labels)")
  }

  func test_promptAskingToVerify_replacesTheGeneralEmailBanner() async throws {
    offerAnAthlete(emailVerified: false)

    try await showHome()

    XCTAssertTrue(labels.contains(Self.title), "No prompt in \(labels)")
    XCTAssertFalse(labels.contains(Self.genericVerifyTitle), "Both banners in \(labels)")
    XCTAssertEqual(labels.filter { $0 == "Resend email" }.count, 1, "\(labels)")
  }
}
