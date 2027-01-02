import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// What the sheet, the card and the pages pass to each other, driven by what VoiceOver can activate.
final class AreaCoachWiringTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let schools = MockSchoolsService()
  private let coaches = MockCoachesService()
  private var taps: [String] = []

  private let loadFailure = "Couldn't load this school's coaches. Close this and try again."
  private let saveFailure = "Couldn't save this coach. Check your connection and try again."
  private let clearFailure = "Couldn't clear this coach. Try again in a moment."
  private let noChoice = "Choose a coach, or add a new one."
  private let answer = SavedAreaCoach(coachId: "c1", source: .staffPage, confirmedOn: "2026-11-20")

  private func coach(_ id: String, _ first: String, email: String? = "coach@example.com") -> Coach {
    Coach(id: id, firstName: first, lastName: "Delgado", email: email, phone: nil,
          position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: "")
  }

  private var jordan: Coach { coach("c1", "Jordan") }
  private var casey: Coach { coach("c2", "Casey") }

  private func school(_ saved: SavedAreaCoach?) -> School {
    let base = AreaCoachMessageTests.school()
    return School(
      id: base.id, userId: "u1", name: base.name, location: nil, city: nil, state: nil, division: "D1",
      conference: nil, ranking: nil, isFavorite: false, website: nil, faviconUrl: nil, twitterHandle: nil,
      instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil, pros: [], cons: [],
      offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
      recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "f1", createdBy: nil,
      updatedBy: nil, createdAt: "", updatedAt: "", areaCoachId: saved?.coachId,
      areaCoachSource: saved?.source?.rawValue, areaCoachConfirmedOn: saved?.confirmedOn)
  }

  private func makeModel() -> AreaCoachViewModel {
    AreaCoachViewModel(
      writeGate: WriteGate(), schoolsService: schools, coachesService: coaches,
      contactService: SchoolContactService(hasRow: { _, _ in false }), cache: InMemoryCache(),
      familyUnitId: { "f1" }, announce: { _ in })
  }

  private func sheet(
    saved: SavedAreaCoach?, coaches list: [Coach], model: AreaCoachViewModel
  ) -> UIWindow {
    schools.stubbedSchool = school(saved)
    let window = host(AreaCoachSheet(
      schoolId: "s1", saved: saved, coaches: list, model: model, familyUnitId: "f1", userId: "u1"
    ) { [weak self] _, coach in self?.taps.append("saved \(coach.id)") })
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 2000)
    return window
  }

  private func shows(_ text: String, in window: UIWindow) async -> [String] {
    await awaitCondition { traverse(window).contains { $0.contains(text) } }
    let labels = traverse(window)
    XCTAssertTrue(labels.contains { $0.contains(text) }, "no \(text): \(labels)")
    return labels
  }

  // MARK: - The sheet

  func test_sheet_savingAgainKeepsTheSavedAnswer() async {
    for saved in [answer, SavedAreaCoach(coachId: "c1", source: .coachReply)] {
      coaches.stubbedCoaches = [jordan, casey]
      schools.areaCoachSaves = []
      let window = sheet(saved: saved, coaches: [jordan, casey], model: makeModel())
      defer { window.isHidden = true }
      await activateElement("Save coach", in: window)
      await awaitCondition { !schools.areaCoachSaves.isEmpty }
      XCTAssertEqual(schools.areaCoachSaves, [saved])
    }
  }

  func test_sheet_aReplacementCoachDoesNotInheritTheSavedAnswer() async {
    coaches.stubbedCoaches = [jordan, casey]
    let window = sheet(saved: answer, coaches: [jordan, casey], model: makeModel())
    defer { window.isHidden = true }
    await activateElement("Casey Delgado ·", in: window)
    // Saving before the pick is on screen would save the coach that was selected before it.
    await awaitCondition {
      traverse(window).contains { $0.hasPrefix("Casey Delgado ·") }
        && VoiceOverProbe.focusableElements(in: window).contains {
          $0.accessibilityLabel?.hasPrefix("Casey Delgado ·") == true && $0.accessibilityTraits.contains(.selected)
        }
    }
    await activateElement("Save coach", in: window)
    await awaitCondition { !schools.areaCoachSaves.isEmpty }
    XCTAssertEqual(
      schools.areaCoachSaves, [SavedAreaCoach(coachId: "c2", confirmedOn: LocalDateString.today())])
  }

  func test_sheet_asksForACoachOnlyUntilOneIsPicked() async {
    coaches.stubbedCoaches = [jordan]
    let window = sheet(saved: nil, coaches: [jordan], model: makeModel())
    defer { window.isHidden = true }
    await activateElement("Save coach", in: window)
    _ = await shows(noChoice, in: window)
    XCTAssertTrue(schools.areaCoachSaves.isEmpty)
    await activateElement("Jordan Delgado ·", in: window)
    await awaitCondition { !traverse(window).contains(noChoice) }
    XCTAssertFalse(traverse(window).contains(noChoice), "\(traverse(window))")
  }

  func test_sheet_addsTheSchoolsOtherCoaches_andSaysWhenTheyCouldNotLoad() async {
    coaches.stubbedCoaches = [jordan, casey]
    let loaded = sheet(saved: nil, coaches: [jordan], model: makeModel())
    defer { loaded.isHidden = true }
    let labels = await shows("Casey Delgado ·", in: loaded)
    XCTAssertEqual(labels.filter { $0.contains("Jordan Delgado ·") }.count, 1, "\(labels)")
    XCTAssertFalse(labels.contains(loadFailure), "\(labels)")

    coaches.shouldThrowFetchCoaches = true
    let failed = sheet(saved: nil, coaches: [jordan], model: makeModel())
    defer { failed.isHidden = true }
    _ = await shows(loadFailure, in: failed)
  }

  func test_sheet_showsAFailedSave_andHandsNothingBack() async {
    coaches.stubbedCoaches = [jordan]
    let window = sheet(saved: answer, coaches: [jordan], model: makeModel())
    defer { window.isHidden = true }
    schools.shouldThrowError = true
    await activateElement("Save coach", in: window)
    _ = await shows(saveFailure, in: window)
    XCTAssertEqual(taps, [])
  }

  func test_sheet_doesNotOpenWithAnEarlierFailure() async {
    coaches.stubbedCoaches = [jordan]
    schools.shouldThrowError = true
    let model = makeModel()
    _ = await model.save(nil, schoolId: "s1", coachName: nil)
    XCTAssertEqual(model.failure, clearFailure)
    let window = sheet(saved: answer, coaches: [jordan], model: model)
    defer { window.isHidden = true }
    await awaitCondition { model.failure == nil }
    let labels = await shows("Jordan Delgado ·", in: window)
    XCTAssertFalse(labels.contains(clearFailure), "\(labels)")
  }

  // MARK: - The card on the school page

  private struct SectionHost: View {
    let page: SchoolDetailViewModel
    let model: AreaCoachViewModel
    let tapped: (String) -> Void

    var body: some View {
      if let school = page.school {
        ScrollView {
          SchoolAreaCoachSection(
            school: school, viewModel: page, model: model,
            onOpenCoach: { tapped("open \($0)") }, onAddCoach: { tapped("add") },
            onMessage: { tapped("message \($0.id)") })
        }
      }
    }
  }

  private func section(
    saved: SavedAreaCoach?, coaches list: [Coach], isPageLoading: Bool = false, reloaded: [Coach]? = nil
  ) -> (UIWindow, SchoolDetailViewModel) {
    let pageCoaches = MockCoachesService()
    pageCoaches.stubbedCoaches = reloaded ?? []
    pageCoaches.shouldThrowFetchCoaches = reloaded == nil
    let page = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: schools, authManager: mockAuth, familyManager: family,
      coachesService: pageCoaches, preferenceService: MockPreferenceService(), cache: MissingCache())
    page.school = school(saved)
    page.coaches = list
    page.isLoading = isPageLoading
    let window = host(SectionHost(page: page, model: makeModel()) { [weak self] in self?.taps.append($0) })
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 2000)
    return (window, page)
  }

  func test_card_actionsReachThePage() async {
    let (saved, _) = section(saved: answer, coaches: [jordan])
    defer { saved.isHidden = true }
    await activateElement("Jordan Delgado recruits your area.", in: saved)
    await activateElement("Introduce yourself", in: saved)
    XCTAssertEqual(taps, ["open c1", "message c1"])

    taps = []
    let (ask, _) = section(saved: nil, coaches: [coach("c2", "Casey", email: nil), jordan])
    defer { ask.isHidden = true }
    await activateElement("Ask Jordan by email", in: ask)
    XCTAssertEqual(taps, ["message c1"], "only a coach with an email address can be asked")

    taps = []
    let (add, _) = section(saved: nil, coaches: [coach("c2", "Casey", email: nil)])
    defer { add.isHidden = true }
    await activateElement("Add a coach with an email address", in: add)
    XCTAssertEqual(taps, ["add"])
  }

  func test_card_waitsForThePagesCoaches() async {
    let (saved, _) = section(saved: answer, coaches: [], isPageLoading: true)
    defer { saved.isHidden = true }
    _ = await shows("Loading your saved coach", in: saved)

    let (empty, _) = section(saved: nil, coaches: [], isPageLoading: true)
    defer { empty.isHidden = true }
    let labels = await shows("Not on the staff page?", in: empty)
    XCTAssertFalse(labels.contains("Add a coach with an email address"), "\(labels)")
  }

  func test_card_retriesTheCoaches() async {
    let (window, page) = section(saved: answer, coaches: [], reloaded: [jordan])
    defer { window.isHidden = true }
    await activateElement("Try again", in: window)
    _ = await shows("Jordan Delgado recruits your area.", in: window)
    XCTAssertEqual(page.coaches, [jordan])
  }

  func test_card_showsHowAndWhenTheAnswerWasFound() async throws {
    let (window, _) = section(saved: answer, coaches: [jordan])
    defer { window.isHidden = true }
    let day = try XCTUnwrap(DateFormatting.parseDateOnly("2026-11-20"))
      .formatted(date: .abbreviated, time: .omitted)
    _ = await shows("Staff page · \(day)", in: window)
  }

  func test_card_showsAFailedClear_untilOneWorks() async {
    let (window, page) = section(saved: answer, coaches: [jordan])
    defer { window.isHidden = true }
    schools.shouldThrowError = true
    await activateElement("Clear", in: window)
    _ = await shows(clearFailure, in: window)
    XCTAssertEqual(page.school?.areaCoachId, "c1")

    schools.shouldThrowError = false
    schools.stubbedSchool = school(nil)
    await activateElement("Clear", in: window)
    await awaitCondition { page.school?.areaCoachId == nil }
    XCTAssertNil(page.school?.areaCoachId, "the page kept the cleared coach")
    let labels = await shows("Save the coach", in: window)
    XCTAssertFalse(labels.contains(clearFailure), "\(labels)")
  }

  func test_card_changeCoachStartsFromTheSavedAnswer() async {
    coaches.stubbedCoaches = [jordan]
    schools.stubbedSchool = school(answer)
    let (window, _) = section(saved: answer, coaches: [jordan])
    defer { window.isHidden = true }
    await activateElement("Change coach", in: window)
    await activateElement("Save coach", in: window)
    await awaitCondition { !schools.areaCoachSaves.isEmpty }
    XCTAssertEqual(schools.areaCoachSaves, [answer])
  }

  func test_card_showsACoachFirstSeenInTheSheet_atOnce() async {
    coaches.stubbedCoaches = [jordan]
    schools.stubbedSchool = school(answer)
    let (window, page) = section(saved: nil, coaches: [])
    defer { window.isHidden = true }
    await activateElement("Save the coach", in: window)
    await activateElement("Jordan Delgado ·", in: window)
    await activateElement("Save coach", in: window)
    await awaitCondition { page.school?.areaCoachId == "c1" }
    XCTAssertEqual(page.school?.areaCoachId, "c1")
    XCTAssertEqual(page.coaches, [jordan], "not in the page's list until it reloads")
  }

  // MARK: - The coach page

  func test_coachPage_showsAnAnswerSavedSinceItWasOpened() async {
    coaches.stubbedCoaches = [jordan]
    schools.stubbedSchool = school(answer)
    let viewModel = CoachDetailViewModel(
      coachId: "c1", allCoaches: [jordan], allSchools: [school(nil)], coachesService: coaches,
      interactionsService: MockInteractionsService(), authManager: mockAuth, cache: MissingCache())
    let window = host(NavigationStack {
      CoachDetailView(
        coachId: "c1", viewModel: viewModel, areaCoachViewModel: makeModel(),
        makeRealtimeService: { MockCoachDetailRealtimeService() })
    })
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 3000)
    defer { window.isHidden = true }
    let labels = await shows("Clear area coach", in: window)
    XCTAssertTrue(labels.contains { $0.contains("Recruits my area") }, "\(labels)")
  }
}
