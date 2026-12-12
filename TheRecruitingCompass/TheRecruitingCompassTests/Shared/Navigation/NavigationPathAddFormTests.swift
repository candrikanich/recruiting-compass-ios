import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Saving from a pushed add form swaps the form for the new item's detail, so Back from the
/// detail returns to the screen the form was opened from.
final class NavigationPathAddFormTests: XCTestCase {
  func testReplaceAddForm_fromCoachesList_leavesOnlyTheNewDetail() {
    var path = NavigationPath([CoachDestination.add])

    path.replaceAddForm(with: CoachDestination.detail("coach-1"))

    XCTAssertEqual(path, NavigationPath([CoachDestination.detail("coach-1")]))
  }

  func testReplaceAddForm_fromSchoolsList_leavesOnlyTheNewDetail() {
    var path = NavigationPath([SchoolDestination.add])

    path.replaceAddForm(with: SchoolDestination.detail("school-1"))

    XCTAssertEqual(path, NavigationPath([SchoolDestination.detail("school-1")]))
  }

  func testReplaceAddForm_keepsEverythingBelowTheForm() {
    var path = NavigationPath()
    path.append(CoachDestination.filteredBySchool("school-1"))
    path.append(CoachDestination.add)

    path.replaceAddForm(with: CoachDestination.detail("coach-1"))

    var expected = NavigationPath()
    expected.append(CoachDestination.filteredBySchool("school-1"))
    expected.append(CoachDestination.detail("coach-1"))
    XCTAssertEqual(path, expected)
    XCTAssertEqual(path.count, 2)
  }

  /// A form at the root of its stack has no entry to remove; the detail is pushed on top.
  func testReplaceAddForm_onEmptyPath_pushesTheDetail() {
    var path = NavigationPath()

    path.replaceAddForm(with: SchoolDestination.detail("school-1"))

    XCTAssertEqual(path, NavigationPath([SchoolDestination.detail("school-1")]))
  }
}
