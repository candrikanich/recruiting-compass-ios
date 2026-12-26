import XCTest
@testable import TheRecruitingCompass

@MainActor
final class InteractionsActivityHistoryLinkTests: SkeletonScreenTestCase {
  /// Activity history has no menu row (#893), so Interactions has to offer it.
  func test_interactionsOffersActivityHistory() async {
    let service = MockInteractionsService()
    service.mockSchools = [.mock(id: "s1", name: "Demo State")]
    service.mockInteractions = [Interaction(
      id: "i1", type: .email, direction: .outbound, schoolId: "s1", coachId: nil, subject: "Demo follow-up",
      content: "Demo content", sentiment: nil, occurredAt: Self.now, loggedBy: Self.athleteId, attachments: [],
      familyUnitId: Self.familyId, createdAt: Self.now, updatedAt: Self.now
    )]
    let window = host(interactions(service, MissingCache()).0)
    let labels = await reachable(in: window) { $0.contains { $0.contains("Activity history") } }
    XCTAssertTrue(labels.contains { $0.contains("Activity history") }, "\(labels)")
  }

  /// An athlete only sees interactions they logged, so a parent doing the logging leaves this list empty.
  func test_emptyListStillOffersActivityHistory() async {
    let window = host(interactions(MockInteractionsService(), MissingCache()).0)
    let labels = await reachable(in: window) { $0.contains { $0.contains("Activity history") } }
    XCTAssertTrue(labels.contains { $0.contains("Activity history") }, "\(labels)")
  }
}
