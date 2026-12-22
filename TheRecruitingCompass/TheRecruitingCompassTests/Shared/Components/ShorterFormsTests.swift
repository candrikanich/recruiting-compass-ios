import XCTest
@testable import TheRecruitingCompass

/// Which problems count as folded away, and what the "More details" row says about them (ios#894).
@MainActor
final class ShorterFormsTests: XCTestCase {
  nonisolated deinit {}

  func testNote_saysNothingWhenOpen_andPutsAProblemFirst() {
    XCTAssertNil(MoreDetailsToggle.note(isExpanded: true, filledIn: ["website"], hasError: true))
    XCTAssertNil(MoreDetailsToggle.note(isExpanded: false, filledIn: [], hasError: false))
    XCTAssertEqual(
      MoreDetailsToggle.note(isExpanded: false, filledIn: ["conference", "website"], hasError: false),
      "Filled in: conference, website")
    XCTAssertEqual(
      MoreDetailsToggle.note(isExpanded: false, filledIn: ["website"], hasError: true), "Something in here needs fixing.")
  }

  func testSchool_onlyFoldedFieldsCount_inFormOrder() {
    XCTAssertNil(SchoolFormErrors(name: "x", city: "x", state: "x", division: "x").firstFoldedField)
    XCTAssertEqual(SchoolFormErrors(website: "x", notes: "x").firstFoldedField, .website)
    XCTAssertEqual(SchoolFormErrors(notes: "x").firstFoldedField, .notes)
  }

  func testCoach_onlyFoldedFieldsCount_inFormOrder() {
    XCTAssertNil(CoachFormErrors(role: "x", firstName: "x", lastName: "x", email: "x", phone: "x").firstFoldedField)
    XCTAssertEqual(CoachFormErrors(instagramHandle: "x", notes: "x").firstFoldedField, .instagram)
  }

  func testSchool_newFormStartsAsResearching_andBlank() {
    let form = SchoolFormState()
    XCTAssertEqual(form.status, .researching)
    XCTAssertFalse(form.hasContent)
    XCTAssertTrue(SchoolFormState(name: "Duke").hasContent)
    XCTAssertTrue(SchoolFormState(division: .d1).hasContent)
    XCTAssertTrue(SchoolFormState(notes: "Met the coach").hasContent)
    XCTAssertEqual(SchoolFormState(conference: "ACC", website: "https://duke.edu").filledInDetails, ["conference", "website"])
  }

  // MARK: - Event end follows the start

  private func makeEvent() -> CreateEventViewModel {
    CreateEventViewModel(eventsService: MockEventsService(), userId: "u1", familyUnitId: "f1")
  }
  private let june1 = Date(timeIntervalSince1970: 1_811_865_600)
  private func days(_ count: Double) -> Date { june1.addingTimeInterval(count * 86_400) }

  func testEvent_endMovesWithTheStart_untilSomeoneSetsIt() {
    let vm = makeEvent()
    vm.handleStartDateChanged(june1)
    vm.handleStartDateChanged(days(19))
    XCTAssertEqual(vm.formData.endDate, days(19))

    vm.formData.endDate = days(21)
    vm.handleStartDateChanged(days(20))
    XCTAssertEqual(vm.formData.endDate, days(21))
  }

  func testEvent_endTimeMovesWithTheStartTime_andGoesWhenItIsTurnedOff() {
    let vm = makeEvent()
    vm.handleStartTimeChanged(june1)
    vm.handleStartTimeChanged(june1.addingTimeInterval(7_200))
    XCTAssertEqual(vm.formData.endTime, june1.addingTimeInterval(10_800))
    vm.handleStartTimeChanged(nil)
    XCTAssertNil(vm.formData.endTime)
  }

  func testEvent_foldedProblemOpensTheSection_visibleOneDoesNot() {
    let vm = makeEvent()
    XCTAssertFalse(vm.validateForm())
    XCTAssertFalse(vm.isShowingMoreDetails)

    vm.formData.url = "example.com"
    XCTAssertFalse(vm.validateForm())
    XCTAssertTrue(vm.isShowingMoreDetails)
    XCTAssertEqual(vm.firstFoldedError, .url)
    XCTAssertEqual(vm.formData.url, "example.com")
  }

  // MARK: - Adding a school from Add coach

  func testCoach_schoolAddedFromTheForm_isChosen() async {
    let service = MockCoachesService()
    let vm = AddCoachViewModel(coachesService: service, familyUnitId: "f1", userId: "u1")
    await vm.loadSchools()
    XCTAssertTrue(vm.schools.isEmpty)

    let school = School.mock(id: "school-1", name: "Duke University")
    service.mockSchools = [school]
    await vm.useNewSchool(school)

    XCTAssertEqual(vm.formState.selectedSchoolId, "school-1")
  }

  func testCoach_schoolAddedFromTheForm_isChosenEvenIfTheReloadFails() async {
    let service = MockCoachesService()
    service.shouldThrowFetchSchools = true
    let vm = AddCoachViewModel(coachesService: service, familyUnitId: "f1", userId: "u1")

    await vm.useNewSchool(School.mock(id: "school-1", name: "Duke University"))

    XCTAssertEqual(vm.schools.map(\.id), ["school-1"])
    XCTAssertEqual(vm.formState.selectedSchoolId, "school-1")
  }
}
