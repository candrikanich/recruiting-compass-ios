import XCTest
@testable import TheRecruitingCompass

/// Typing a school name by hand, against the real bundled list (#930): each letter used to be looked up, and the
/// first loose match stuck.
@MainActor
final class AddSchoolTypedNameTests: XCTestCase {
  nonisolated deinit {}

  private func makeViewModel() -> AddSchoolViewModel {
    AddSchoolViewModel(schoolsService: MockSchoolsService(), familyUnitId: "test-family-123", userId: "test-user-456")
  }

  /// Types a name the way the form reports it: one change per letter, with each lookup finishing before the next.
  private func type(_ name: String, into vm: AddSchoolViewModel) async {
    for length in 1...name.count {
      let typed = String(name.prefix(length))
      vm.formState.name = typed
      vm.handleNameChanged(typed)
      await vm.performNcaaLookup(for: typed, collegeId: nil)
    }
  }

  func testTypingAName_fillsInThatSchool_notOnePassedOnTheWay() async {
    for (name, conference) in [
      ("Boston College", "Atlantic Coast Conference"),
      ("Washington State University", "Pac-12 Conference"),
      ("University of Alabama at Birmingham", "American Conference")
    ] {
      let vm = makeViewModel()

      await type(name, into: vm)

      XCTAssertEqual(vm.formState.division, .d1, name)
      XCTAssertEqual(vm.formState.conference, conference, name)
    }
  }

  func testTypingPastAListedSchool_takesItsDivisionBackOut() async {
    let vm = makeViewModel()
    await type("University of Alabama", into: vm)
    XCTAssertEqual(vm.formState.conference, "Southeastern Conference")

    await type("University of Alabama Online", into: vm)

    XCTAssertNil(vm.formState.division)
    XCTAssertEqual(vm.formState.conference, "")
  }

  func testTypingAName_neverChangesWhatThePersonSet() async {
    let vm = makeViewModel()
    vm.formState.division = .d3
    vm.formState.conference = "My conference"

    await type("Boston College", into: vm)

    XCTAssertEqual(vm.formState.division, .d3)
    XCTAssertEqual(vm.formState.conference, "My conference")
  }

  func testTypingAName_keepsAConferenceThePersonTyped() async {
    let vm = makeViewModel()
    vm.formState.conference = "My conference"

    await type("Boston College", into: vm)

    XCTAssertEqual(vm.formState.division, .d1)
    XCTAssertEqual(vm.formState.conference, "My conference")
  }

  func testChangingTheName_keepsADivisionThePersonCorrected() async {
    let vm = makeViewModel()
    await type("Boston College", into: vm)
    vm.formState.division = .d2

    vm.formState.name = "Boston College North"
    vm.handleNameChanged("Boston College North")

    XCTAssertEqual(vm.formState.division, .d2)
    XCTAssertEqual(vm.formState.conference, "")
  }
}
