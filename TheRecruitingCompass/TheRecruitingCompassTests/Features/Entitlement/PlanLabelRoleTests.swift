import XCTest
@testable import TheRecruitingCompass

@MainActor
final class PlanLabelRoleTests: XCTestCase {
  nonisolated deinit {}

  private let readOnlyCopyForAthletes = "Your plan is read-only right now. A parent can choose a plan for your family."
  private let parentReadOnlyCopy = "Read-only — subscription needed"

  private func store(_ status: SubscriptionStatus, periodEnd: Date? = nil) async -> EntitlementStore {
    let mock = MockEntitlementService()
    mock.subscription = FamilySubscription(
      familyUnitId: "fam-1", status: status, source: "test", trialEndsAt: nil, currentPeriodEnd: periodEnd
    )
    let store = EntitlementStore(service: mock)
    await store.load(familyUnitId: "fam-1")
    return store
  }

  func test_readOnly_parentKeepsTheSubscriptionPrompt() async {
    let store = await store(.readOnly)
    XCTAssertEqual(store.planLabel(for: .parent), parentReadOnlyCopy)
  }

  func test_readOnly_athleteAndMissingRoleGetNeutralCopy() async {
    let store = await store(.readOnly)
    XCTAssertEqual(store.planLabel(for: .player), readOnlyCopyForAthletes)
    XCTAssertEqual(store.planLabel(for: nil), readOnlyCopyForAthletes)
  }

  func test_unknownStatus_athleteGetsNeutralCopyParentKeepsPrompt() async {
    let store = await store(.unknown)
    XCTAssertEqual(store.planLabel(for: .parent), parentReadOnlyCopy)
    XCTAssertEqual(store.planLabel(for: .player), readOnlyCopyForAthletes)
  }

  func test_athleteNeverSeesPurchaseOrRenewalLanguage() async {
    let renewal = Date(timeIntervalSince1970: 1_800_000_000)
    for status in [SubscriptionStatus.readOnly, .unknown, .active, .trialing, .founding, .comp] {
      let store = await store(status, periodEnd: renewal)
      for role in [UserRole.player, nil] {
        let label = store.planLabel(for: role).lowercased()
        XCTAssertFalse(label.contains("subscription needed"), "\(status) \(String(describing: role)): \(label)")
        XCTAssertFalse(label.contains("renews"), "\(status) \(String(describing: role)): \(label)")
      }
    }
  }

  func test_activeAthleteStillSeesTheCurrentPlanWithoutRenewalDate() async {
    let store = await store(.active, periodEnd: Date(timeIntervalSince1970: 1_800_000_000))
    XCTAssertTrue(store.planLabel(for: .parent).hasPrefix("Active — renews"))
    XCTAssertEqual(store.planLabel(for: .player), "Active")
  }
}
