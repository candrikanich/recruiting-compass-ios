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

  /// The school card once it has looked up who the family has contacted. Nil for a lookup that failed.
  private func cardLabels(
    saved: Bool, isContacted: Bool?, flags: FeatureFlagStore
  ) async -> [String] {
    // The second table is only read when the first doesn't already answer yes.
    let looked = XCTestExpectation(description: "looked up who has been contacted")
    looked.expectedFulfillmentCount = isContacted == true ? 1 : 2
    let contacts = SchoolContactService(hasRow: { _, schoolId in
      XCTAssertEqual(schoolId, "s1")
      looked.fulfill()
      guard let isContacted else { throw URLError(.notConnectedToInternet) }
      return isContacted
    })
    let model = AreaCoachViewModel(
      writeGate: WriteGate(), schoolsService: MockSchoolsService(), coachesService: MockCoachesService(),
      contactService: contacts, familyUnitId: { "f1" })
    let school = AreaCoachMessageTests.school(areaCoachId: saved ? "c1" : nil, source: saved ? "staff_page" : nil)
    let window = host(AreaCoachCard(
      school: school, coaches: [areaCoach], isLoadingCoaches: false, model: model, familyUnitId: "f1", userId: "u1",
      onChanged: { _, _ in }, onRetryCoaches: {}, onOpenCoach: { _ in }, onAddCoach: {}, onMessage: { _ in }
    ).environment(flags))
    defer { window.isHidden = true }
    await fulfillment(of: [looked], timeout: 30)
    await awaitCondition { model.interactions != nil && model.isSchoolContacted == isContacted }
    XCTAssertNotNil(model.interactions)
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

  func test_card_doesNotOfferToAsk_whenPastContactCouldNotBeChecked() async throws {
    let unknown = await cardLabels(saved: false, isContacted: nil, flags: try flags())
    XCTAssertTrue(unknown.contains("Save the coach"), "\(unknown)")
    XCTAssertFalse(unknown.contains("Ask Jordan by email"), "\(unknown)")
  }

  // MARK: - Saving from the screens

  func test_sheet_saysTheSavedCoachsName() async {
    let schools = MockSchoolsService()
    schools.stubbedSchool = AreaCoachMessageTests.school(areaCoachId: "c1")
    let coaches = MockCoachesService()
    coaches.stubbedCoaches = [areaCoach]
    var said: [String] = []
    var handedBack: [String] = []
    let model = AreaCoachViewModel(
      writeGate: WriteGate(), schoolsService: schools, coachesService: coaches, cache: InMemoryCache(),
      familyUnitId: { "f1" }, announce: { said.append($0) })
    let window = host(AreaCoachSheet(
      schoolId: "s1", saved: nil, coaches: [areaCoach], model: model, initialCoachId: "c1",
      familyUnitId: "f1", userId: "u1"
    ) { school, coach in handedBack = [school.id, coach.id] })
    defer { window.isHidden = true }
    await activateElement("Save coach", in: window)
    await awaitCondition { !handedBack.isEmpty }
    XCTAssertEqual(said, ["Jordan Delgado saved as your area coach"])
    XCTAssertEqual(handedBack, ["s1", "c1"])
    XCTAssertEqual(schools.areaCoachSaveIds, ["s1"])
  }

  func test_coachPage_failedClear_isShown() async {
    let schools = MockSchoolsService()
    schools.shouldThrowError = true
    let model = AreaCoachViewModel(
      writeGate: WriteGate(), schoolsService: schools, coachesService: MockCoachesService(),
      familyUnitId: { "f1" }, announce: { _ in })
    let page = CoachDetailViewModel(coachId: "c1", coachesService: MockCoachesService())
    var isMarking = false
    AreaCoachMarking.toggle(
      areaCoach, school: AreaCoachMessageTests.school(areaCoachId: "c1"), model: model, viewModel: page,
      isMarking: Binding(get: { isMarking }, set: { isMarking = $0 }))
    await awaitCondition { page.errorMessage != nil }
    XCTAssertEqual(page.errorMessage, "Couldn't clear this coach. Try again in a moment.")
    XCTAssertEqual(schools.areaCoachSaves, [nil])
    XCTAssertEqual(schools.areaCoachSaveIds, ["s1"])
    XCTAssertFalse(isMarking, "a clear opens no form")
  }

  // MARK: - "Recruits my area"

  private func badgeCount(in window: UIWindow, waitingFor name: String) async -> (count: Int, labels: [String]) {
    let labels = await reachable(in: window) { $0.contains { $0.contains(name) } }
    XCTAssertTrue(labels.contains { $0.contains(name) }, "\(name) never showed: \(labels)")
    return (labels.joined(separator: "\n").components(separatedBy: badge).count - 1, labels)
  }

  /// The school page itself, so its own wiring to the coaches panel is what's read.
  private func schoolPage(
    areaCoachId: String, coaches list: [Coach], width: CGFloat = 390, sizeClass: UserInterfaceSizeClass = .compact
  ) async -> (UIWindow, SchoolDetailViewModel) {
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
    let card = AreaCoachViewModel(
      writeGate: viewModel.writeGate, schoolsService: schools, coachesService: coaches,
      contactService: SchoolContactService(hasRow: { _, _ in false }), cache: InMemoryCache(), familyUnitId: { "f1" })
    let window = host(NavigationStack {
      SchoolDetailView(schoolId: "s1", viewModel: viewModel, areaCoachViewModel: card)
    }.environment(family).environment(\.horizontalSizeClass, sizeClass))
    window.frame = CGRect(x: 0, y: 0, width: width, height: 4000)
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

  func test_schoolPage_showsTheAreaCoachCard_inBothLayouts() async {
    let layouts: [(CGFloat, UserInterfaceSizeClass)] = [(390, .compact), (1000, .regular)]
    for (width, sizeClass) in layouts {
      let (window, _) = await schoolPage(areaCoachId: "c1", coaches: [areaCoach], width: width, sizeClass: sizeClass)
      defer { window.isHidden = true }
      let labels = await reachable(in: window) { $0.contains("Who recruits your area") }
      XCTAssertTrue(labels.contains("Who recruits your area"), "\(width): \(labels)")
    }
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

extension SkeletonScreenTestCase {
  /// Polls for up to ~30 s, so a slow machine isn't a failure.
  @nonobjc func awaitCondition(_ done: () -> Bool) async {
    var tries = 0
    while tries < 600, !done() {
      try? await Task.sleep(for: .milliseconds(50))
      tries += 1
    }
  }

  /// Waits for what VoiceOver reaches under a label starting this way, then activates it.
  func activateElement(_ label: String, in window: UIWindow, file: StaticString = #filePath, line: UInt = #line) async {
    func match() -> NSObject? {
      _ = traverse(window)
      return VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel?.hasPrefix(label) == true }
    }
    await awaitCondition { match() != nil }
    XCTAssertEqual(
      match()?.accessibilityActivate(), true, "no \(label): \(traverse(window))", file: file, line: line)
  }
}
