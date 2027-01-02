import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// What the school card, coach cards and coach lists put on screen, read the way VoiceOver reads them.
final class AreaCoachScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let badge = "Recruits my area"

  private func coach(_ id: String, _ first: String) -> Coach {
    Coach(id: id, firstName: first, lastName: "Delgado", email: "\(first)@example.com", phone: nil,
          position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: "")
  }

  private var areaCoach: Coach { coach("c1", "Jordan") }
  private var otherCoach: Coach { coach("c2", "Casey") }

  private func flags(off key: FeatureKey? = nil) throws -> FeatureFlagStore {
    let defaults = try XCTUnwrap(UserDefaults(suiteName: "area-coach-\(UUID().uuidString)"))
    defaults.set(key.map { [$0.rawValue] } ?? [], forKey: FeatureFlagStore.persistedKey)
    return FeatureFlagStore(service: MockFeatureFlagService(), defaults: defaults)
  }

  /// The school card once it has looked up who the family has contacted.
  private func cardLabels(
    saved: Bool, isContacted: Bool, flags: FeatureFlagStore
  ) async -> [String] {
    let model = AreaCoachViewModel(
      writeGate: WriteGate(), schoolsService: MockSchoolsService(), coachesService: MockCoachesService(),
      contactService: SchoolContactService(hasRow: { _, _ in isContacted }), familyUnitId: { "f1" })
    let school = AreaCoachMessageTests.school(areaCoachId: saved ? "c1" : nil, source: saved ? "staff_page" : nil)
    let window = host(AreaCoachCard(
      school: school, coaches: [areaCoach], isLoadingCoaches: false, model: model, familyUnitId: "f1", userId: "u1",
      onChanged: { _, _ in }, onRetryCoaches: {}, onOpenCoach: { _ in }, onAddCoach: {}, onMessage: { _ in }
    ).environment(flags))
    defer { window.isHidden = true }
    for _ in 0..<60 where model.isSchoolContacted == nil {
      try? await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertEqual(model.isSchoolContacted, isContacted)
    try? await Task.sleep(for: .milliseconds(300))
    return traverse(window)
  }

  // MARK: - The card's offers

  func test_card_offersToAsk_onlyBeforeAnyoneAtTheSchoolIsContacted() async throws {
    let fresh = await cardLabels(saved: false, isContacted: false, flags: try flags())
    XCTAssertTrue(fresh.contains("Ask Jordan by email"), "\(fresh)")
    let contacted = await cardLabels(saved: false, isContacted: true, flags: try flags())
    XCTAssertTrue(contacted.contains("Save the coach"), "\(contacted)")
    XCTAssertFalse(contacted.contains("Ask Jordan by email"), "\(contacted)")
  }

  func test_card_offersNoMessage_whileMessagingIsSwitchedOff() async throws {
    let empty = await cardLabels(saved: false, isContacted: false, flags: try flags(off: .athleteMessages))
    XCTAssertTrue(empty.contains("Save the coach"), "\(empty)")
    XCTAssertFalse(empty.contains("Ask Jordan by email"), "\(empty)")

    let on = await cardLabels(saved: true, isContacted: false, flags: try flags())
    XCTAssertTrue(on.contains("Introduce yourself"), "\(on)")
    let off = await cardLabels(saved: true, isContacted: false, flags: try flags(off: .athleteMessages))
    XCTAssertTrue(off.contains("Change coach"), "\(off)")
    XCTAssertFalse(off.contains("Introduce yourself"), "\(off)")
  }

  // MARK: - "Recruits my area"

  private func badgeCount(in window: UIWindow, waitingFor name: String) async -> (count: Int, labels: [String]) {
    let labels = await reachable(in: window) { $0.contains { $0.contains(name) } }
    XCTAssertTrue(labels.contains { $0.contains(name) }, "\(name) never showed: \(labels)")
    return (labels.joined(separator: "\n").components(separatedBy: badge).count - 1, labels)
  }

  /// The school page itself, so its own wiring to the coaches panel is what's read.
  private func schoolPage(areaCoachId: String, coaches list: [Coach]) async -> (UIWindow, SchoolDetailViewModel) {
    let schools = MockSchoolsService()
    schools.stubbedSchool = AreaCoachMessageTests.school(areaCoachId: areaCoachId)
    let coaches = MockCoachesService()
    coaches.stubbedCoaches = list
    let viewModel = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: schools, authManager: mockAuth, familyManager: family,
      collegeService: MockCollegeScorecardService(), coachesService: coaches,
      preferenceService: MockPreferenceService(), cache: MissingCache(),
      makeContactWindowService: { ContactWindowServiceImpl(fetch: { [] }) })
    await viewModel.loadSchool()
    let window = host(NavigationStack { SchoolDetailView(schoolId: "s1", viewModel: viewModel) }.environment(family))
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 4000)
    return (window, viewModel)
  }

  func test_schoolPage_marksTheAreaCoach_andNobodyElse() async {
    let (window, _) = await schoolPage(areaCoachId: "c1", coaches: [areaCoach, otherCoach])
    defer { window.isHidden = true }
    let both = await badgeCount(in: window, waitingFor: "Casey Delgado")
    XCTAssertEqual(both.count, 1, "\(both.labels)")

    let (others, _) = await schoolPage(areaCoachId: "c1", coaches: [otherCoach])
    defer { others.isHidden = true }
    let none = await badgeCount(in: others, waitingFor: "Casey Delgado")
    XCTAssertEqual(none.count, 0, "\(none.labels)")
  }

  func test_schoolSidebar_marksTheAreaCoach() async {
    let school = AreaCoachMessageTests.school(areaCoachId: "c1")
    let coaches = MockCoachesService()
    coaches.stubbedCoaches = [areaCoach, otherCoach]
    let viewModel = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: MockSchoolsService(), authManager: mockAuth, familyManager: family,
      coachesService: coaches, preferenceService: MockPreferenceService(), cache: MissingCache())
    await viewModel.loadCoaches()
    let window = host(ScrollView {
      SchoolDetailSidebar(
        school: school, viewModel: viewModel, onLogInteraction: {}, onQuickComm: {}, onManageCoaches: {},
        onAddCoach: {}, onSelectCoach: { _ in }, onQuickCommunication: { _ in }, coachCount: 2,
        coachTextReply: .constant(CoachTextReplyLaunch()))
    })
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 3000)
    defer { window.isHidden = true }
    let shown = await badgeCount(in: window, waitingFor: "Casey Delgado")
    XCTAssertEqual(shown.count, 1, "\(shown.labels)")
  }

  func test_coachList_marksTheAreaCoach_andNobodyElse() async {
    func list(_ shown: [Coach]) -> UIWindow {
      let coaches = MockCoachesService()
      coaches.stubbedSchools = [AreaCoachMessageTests.school(areaCoachId: "c1")]
      coaches.stubbedCoaches = shown
      let viewModel = CoachesListViewModel(
        coachesService: coaches, familyManager: family, authManager: mockAuth, cache: MissingCache())
      let window = host(CoachesListView(viewModel: viewModel).environment(family))
      window.frame = CGRect(x: 0, y: 0, width: 390, height: 3000)
      return window
    }
    let window = list([areaCoach, otherCoach])
    defer { window.isHidden = true }
    let both = await badgeCount(in: window, waitingFor: "Casey Delgado")
    XCTAssertEqual(both.count, 1, "\(both.labels)")

    let others = list([otherCoach])
    defer { others.isHidden = true }
    let none = await badgeCount(in: others, waitingFor: "Casey Delgado")
    XCTAssertEqual(none.count, 0, "\(none.labels)")
  }
}
