import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Hosts the real Plan screen to pin which role PlanView passes to `EntitlementStore.planTrialLine(for:)`.
/// List does not render through ImageRenderer, and the hosted cell exposes no accessibility text without an
/// accessibility client, so the trial line is detected by the "Current plan" cell's height (149pt with it, 71pt
/// without, at 390pt wide).
@MainActor
final class PlanViewTrialLineRenderingTests: XCTestCase {
  nonisolated deinit {}

  /// One extra line of subheadline text; the trial line wraps to several.
  private let trialLineMinHeight: CGFloat = 20

  func test_parentSeesTrialLineOnPlan() throws {
    let shown = try currentPlanCellHeight(role: .parent, countdownVisible: true)
    let held = try currentPlanCellHeight(role: .parent, countdownVisible: false)
    XCTAssertGreaterThan(shown, held + trialLineMinHeight)
  }

  func test_athleteDoesNotSeeTrialLineOnPlan() throws {
    let parent = try currentPlanCellHeight(role: .parent, countdownVisible: true)
    let athlete = try currentPlanCellHeight(role: .player, countdownVisible: true)
    XCTAssertGreaterThan(parent, athlete + trialLineMinHeight)
  }

  /// PlanView must pass the signed-in role to `footerCopy(for:)`: the parent footer adds the support-email sentence,
  /// so it wraps taller than the athlete's one-sentence footer. The hosted list exposes no text, hence the height.
  func test_parentFooterIsTallerThanAthleteFooter() throws {
    let parent = try footerHeight(role: .parent)
    let athlete = try footerHeight(role: .player)
    XCTAssertGreaterThan(parent, athlete + 10, "parent \(parent), athlete \(athlete)")
  }

  // MARK: - Hosting

  private func currentPlanCellHeight(role: UserRole, countdownVisible: Bool) throws -> CGFloat {
    try withHostedPlan(role: role, countdownVisible: countdownVisible) { window in
      let list = try XCTUnwrap(Self.first(UICollectionView.self, in: window))
      return try XCTUnwrap(list.cellForItem(at: IndexPath(item: 0, section: 0))).bounds.height
    }
  }

  /// Height of the first section's footer, the only place PlanView shows the plan coverage copy.
  func footerHeight(role: UserRole) throws -> CGFloat {
    try withHostedPlan(role: role, countdownVisible: true) { window in
      let list = try XCTUnwrap(Self.first(UICollectionView.self, in: window))
      let footers = list.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter)
      return try XCTUnwrap(footers.map(\.bounds.height).max(), "no section footer was rendered")
    }
  }

  private func withHostedPlan<Result>(
    role: UserRole, countdownVisible: Bool, _ measure: (UIWindow) throws -> Result
  ) throws -> Result {
    let root = NavigationStack { PlanView() }
      .environment(makeStore(countdownVisible: countdownVisible))
      .environment(makeAuth(role: role))
      .environment(makeFamily())
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    window.rootViewController = UIHostingController(rootView: root)
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    // PlanView's `.task` loads the plan from the mock; give it and the List time to settle.
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    window.layoutIfNeeded()
    return try measure(window)
  }

  private func makeStore(countdownVisible: Bool) -> EntitlementStore {
    let mock = MockEntitlementService()
    mock.subscription = .trialing(daysLeft: 14)
    mock.countdownVisible = countdownVisible
    return EntitlementStore(service: mock)
  }

  private func makeAuth(role: UserRole) -> AuthManager {
    let auth = AuthManager(supabaseManager: MockSupabaseManager(), biometricService: MockBiometricService())
    // A fresh AuthManager starts a session restore that clears `user`; let it finish first.
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    auth.user = User(
      id: "user-1", email: "family@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: role
    )
    return auth
  }

  private func makeFamily() -> FamilyManager {
    let family = FamilyManager(familyService: MockFamilyService(), authManager: MockAuthManager())
    family.currentMember = FamilyMember(
      id: "member-1", userId: "user-1", familyUnitId: "fam-1", role: "parent",
      addedAt: "2025-01-01T00:00:00Z", user: nil
    )
    return family
  }

  private static func first<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
    if let match = view as? T { return match }
    for sub in view.subviews {
      if let match = first(type, in: sub) { return match }
    }
    return nil
  }
}
